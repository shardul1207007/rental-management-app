const { onSchedule } = require('firebase-functions/v2/scheduler');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

/**
 * Scheduled job running on the 1st of every month at 00:05 IST
 * to auto-generate monthly bills for all active tenancies.
 */
exports.generateMonthlyBills = onSchedule(
  {
    schedule: '5 0 1 * *',
    timeZone: 'Asia/Kolkata',
  },
  async () => {
    const now = new Date();
    const billingMonth = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;

    const tenanciesSnap = await db
      .collection('tenancies')
      .where('status', 'in', ['active', 'notice_given'])
      .get();

    const batch = db.batch();
    let count = 0;

    for (const tenancyDoc of tenanciesSnap.docs) {
      const t = tenancyDoc.data();
      const billId = `${tenancyDoc.id}_${billingMonth}`;
      const billRef = db.collection('monthly_bills').doc(billId);
      const existing = await billRef.get();
      if (existing.exists) continue;

      const roomSnap = await db.collection('rooms').doc(t.room_id).get();
      const propSnap = await db.collection('properties').doc(t.property_id).get();
      const room = roomSnap.data() || {};
      const prop = propSnap.data() || {};

      const isShop = t.room_category === 'Shop';
      const unitRate = isShop
        ? Number(prop.commercial_electricity_rate || 12)
        : Number(prop.residential_electricity_rate || 9);

      const dueDay = Number(t.rent_due_day || 5);
      const daysInMonth = new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate();
      const clampedDay = Math.min(dueDay, daysInMonth);
      const dueDate = new Date(now.getFullYear(), now.getMonth(), clampedDay, 23, 59, 59);
      const baseRent = Number(t.agreed_monthly_rent || 0);

      batch.set(billRef, {
        id: billId,
        property_id: t.property_id,
        room_id: t.room_id,
        room_number: t.room_number,
        room_category: t.room_category,
        tenancy_id: tenancyDoc.id,
        owner_id: t.owner_id,
        tenant_uid: t.tenant_uid || null,
        tenant_name: t.tenant_name,
        tenant_phone: t.tenant_phone,
        billing_month: billingMonth,
        base_rent: baseRent,
        carry_forward_amount: 0,
        meter_prev_reading: Number(room.last_meter_reading || t.opening_meter_reading || 0),
        meter_curr_reading: Number(room.last_meter_reading || t.opening_meter_reading || 0),
        units_consumed: 0,
        electricity_rate_per_unit: unitRate,
        light_bill_amount: 0,
        is_flat_light_bill: false,
        meter_photo_url: null,
        light_bill_status: 'awaiting_reading',
        total_payable: baseRent,
        amount_paid: 0,
        balance_pending: baseRent,
        due_date: admin.firestore.Timestamp.fromDate(dueDate),
        extended_due_date: null,
        status: 'awaiting_reading',
        payment_mode: null,
        payment_screenshot_url: null,
        payment_note: null,
        rejection_reason: null,
        paid_at: null,
        verified_at: null,
        created_at: admin.firestore.FieldValue.serverTimestamp(),
        updated_at: admin.firestore.FieldValue.serverTimestamp(),
      });

      if (t.status !== 'notice_given') {
        batch.update(db.collection('rooms').doc(t.room_id), {
          status: 'due',
          updated_at: admin.firestore.FieldValue.serverTimestamp(),
        });
      }

      count++;
      if (count % 400 === 0) {
        await batch.commit();
      }
    }

    if (count % 400 !== 0) {
      await batch.commit();
    }
  }
);

/**
 * Dispatches FCM push notifications queued by client actions
 * (broadcasts, meter readings ready, payment proofs, partial requests, vacate notices).
 */
exports.dispatchQueuedNotification = onDocumentCreated(
  'notifications_queue/{notifId}',
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const payload = {
      notification: {
        title: data.title || 'Rental Update',
        body: data.body || '',
      },
      data: data.data || {},
    };

    try {
      if (data.target_topic) {
        await admin.messaging().send({ ...payload, topic: data.target_topic });
      } else if (data.target_uid) {
        const userSnap = await db.collection('users').doc(data.target_uid).get();
        const tokens = userSnap.data()?.fcm_tokens || [];
        if (tokens.length > 0) {
          await admin.messaging().sendEachForMulticast({
            ...payload,
            tokens,
          });
        }
      }
    } finally {
      await event.data.ref.delete();
    }
  }
);

/**
 * Daily scheduled reminder job (09:00 IST) checking unpaid monthly bills
 * whose due date falls within each property's configured lead days (default: 5 days).
 */
exports.sendUpcomingRentReminders = onSchedule(
  {
    schedule: '0 9 * * *',
    timeZone: 'Asia/Kolkata',
  },
  async () => {
    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const billsSnap = await db
      .collection('monthly_bills')
      .where('balance_pending', '>', 0)
      .get();

    const propCache = new Map();
    const batch = db.batch();
    let count = 0;

    for (const billDoc of billsSnap.docs) {
      const b = billDoc.data();
      if (b.status === 'paid' || b.status === 'pending_approval') continue;

      let leadDays = 5;
      if (b.property_id) {
        if (!propCache.has(b.property_id)) {
          const propSnap = await db.collection('properties').doc(b.property_id).get();
          propCache.set(b.property_id, propSnap.data() || {});
        }
        const prop = propCache.get(b.property_id);
        if (typeof prop.rent_reminder_days_before_due === 'number') {
          leadDays = prop.rent_reminder_days_before_due;
        }
      }

      const rawDue = b.extended_due_date || b.due_date;
      if (!rawDue || !rawDue.toDate) continue;
      const dueObj = rawDue.toDate();
      const dueStart = new Date(dueObj.getFullYear(), dueObj.getMonth(), dueObj.getDate());
      const daysUntil = Math.round((dueStart - todayStart) / 86400000);
      if (daysUntil > leadDays || daysUntil < 0) continue;

      const reminderDocId = `auto_rem_${billDoc.id}`;
      const reminderRef = db.collection('issues_notices').doc(reminderDocId);
      const existing = await reminderRef.get();
      if (existing.exists) continue;

      const dueText = `${String(dueStart.getDate()).padStart(2, '0')}/${String(dueStart.getMonth() + 1).padStart(2, '0')}/${dueStart.getFullYear()}`;
      const title = daysUntil === 0
        ? `Rent Due Today — Pay ₹${Math.round(b.balance_pending || 0)}`
        : `Rent Due in ${daysUntil} Day(s) — Pay ₹${Math.round(b.balance_pending || 0)}`;
      const description = `Friendly reminder: Please pay ${b.billing_month || ''} rent (₹${Math.round(b.balance_pending || 0)}) by ${dueText}.`;

      batch.set(reminderRef, {
        id: reminderDocId,
        property_id: b.property_id,
        room_id: b.room_id,
        room_number: b.room_number,
        tenancy_id: b.tenancy_id,
        owner_id: b.owner_id,
        tenant_uid: b.tenant_uid || null,
        tenant_name: b.tenant_name || '',
        type: 'rent_reminder',
        title,
        description,
        status: 'open',
        billing_month: b.billing_month || null,
        created_at: admin.firestore.FieldValue.serverTimestamp(),
        updated_at: admin.firestore.FieldValue.serverTimestamp(),
      });

      if (b.tenant_uid) {
        const qRef = db.collection('notifications_queue').doc();
        batch.set(qRef, {
          target_uid: b.tenant_uid,
          title: `${title} (${b.room_number || ''})`,
          body: description,
          data: {
            type: 'rent_reminder',
            bill_id: billDoc.id,
            tenancy_id: b.tenancy_id || '',
          },
          created_at: admin.firestore.FieldValue.serverTimestamp(),
        });
      }

      count++;
      if (count % 200 === 0) {
        await batch.commit();
      }
    }

    if (count % 200 !== 0) {
      await batch.commit();
    }
  }
);
