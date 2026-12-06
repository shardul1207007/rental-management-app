import 'dart:math' as math;
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';
import '../constants/app_constants.dart';
import '../constants/enums.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_utils.dart';
import '../utils/validators.dart';
import 'billing_service.dart';
import 'messaging_service.dart';

class RoomSetupDraft {
  RoomSetupDraft({
    required this.roomNumber,
    required this.category,
    required this.monthlyRent,
    required this.securityDeposit,
    this.carpetAreaSqFt,
    this.ratePerSqFt,
    this.shopFrontage,
  });

  final String roomNumber;
  final RoomCategory category;
  final double monthlyRent;
  final double securityDeposit;
  final double? carpetAreaSqFt;
  final double? ratePerSqFt;
  final ShopFrontage? shopFrontage;
}

class FirestoreService {
  FirestoreService({
    FirebaseFirestore? firestore,
    MessagingService? messaging,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _messaging = messaging ?? MessagingService();

  final FirebaseFirestore _firestore;
  final MessagingService _messaging;

  // ---------------------------------------------------------------------------
  // PROPERTIES & SETUP WIZARD
  // ---------------------------------------------------------------------------

  Stream<List<Property>> watchOwnerProperties(String ownerId) {
    return _firestore
        .collection(AppConstants.propertiesCollection)
        .where('owner_id', isEqualTo: ownerId)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Property.fromMap(d.data(), docId: d.id))
            .toList());
  }

  Stream<Property?> watchProperty(String propertyId) {
    return _firestore
        .collection(AppConstants.propertiesCollection)
        .doc(propertyId)
        .snapshots()
        .map((d) => d.exists && d.data() != null
            ? Property.fromMap(d.data()!, docId: d.id)
            : null);
  }

  Future<Property> createPropertyWithRooms({
    required String ownerId,
    required String ownerName,
    required String ownerPhone,
    required String name,
    required String city,
    required String locality,
    required String fullAddress,
    double? latitude,
    double? longitude,
    required double residentialElectricityRate,
    required double commercialElectricityRate,
    required List<RoomCategory> activeCategories,
    required List<RoomSetupDraft> rooms,
    bool isPublicListed = true,
    bool showOwnerPhonePublicly = false,
  }) async {
    final now = DateTime.now();
    final propRef =
        _firestore.collection(AppConstants.propertiesCollection).doc();

    final property = Property(
      id: propRef.id,
      ownerId: ownerId,
      ownerName: ownerName,
      ownerPhone: AppValidators.normalizePhone(ownerPhone),
      name: name.trim(),
      city: city.trim(),
      locality: locality.trim(),
      fullAddress: fullAddress.trim(),
      latitude: latitude,
      longitude: longitude,
      residentialElectricityRate: residentialElectricityRate,
      commercialElectricityRate: commercialElectricityRate,
      isPublicListed: isPublicListed,
      showOwnerPhonePublicly: showOwnerPhonePublicly,
      activeCategories: activeCategories,
      createdAt: now,
      updatedAt: now,
    );

    final batch = _firestore.batch();
    batch.set(propRef, property.toMap());

    for (final draft in rooms) {
      final roomRef = _firestore.collection(AppConstants.roomsCollection).doc();
      final room = Room(
        id: roomRef.id,
        propertyId: propRef.id,
        ownerId: ownerId,
        roomNumber: draft.roomNumber.trim(),
        category: draft.category,
        monthlyRent: draft.monthlyRent,
        securityDeposit: draft.securityDeposit,
        status: RoomStatus.vacant,
        carpetAreaSqFt: draft.carpetAreaSqFt,
        ratePerSqFt: draft.ratePerSqFt,
        shopFrontage: draft.shopFrontage,
        propertyName: property.name,
        city: property.city,
        locality: property.locality,
        isPublicListed: isPublicListed,
        showOwnerPhonePublicly: showOwnerPhonePublicly,
        ownerPhone: property.ownerPhone,
        updatedAt: now,
      );
      batch.set(roomRef, room.toMap());
    }

    batch.set(
      _firestore.collection(AppConstants.usersCollection).doc(ownerId),
      {
        'active_property_id': propRef.id,
        'full_name': ownerName,
        'updated_at': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
    return property;
  }

  Future<void> updatePropertyPrivacyAndRates({
    required Property property,
    required bool isPublicListed,
    required bool showOwnerPhonePublicly,
    required double residentialRate,
    required double commercialRate,
    int? defaultRentGraceDaysAfterDeposit,
    int? rentReminderDaysBeforeDue,
  }) async {
    final batch = _firestore.batch();
    final propRef = _firestore
        .collection(AppConstants.propertiesCollection)
        .doc(property.id);

    batch.update(propRef, {
      'is_public_listed': isPublicListed,
      'show_owner_phone_publicly': showOwnerPhonePublicly,
      'residential_electricity_rate': residentialRate,
      'commercial_electricity_rate': commercialRate,
      if (defaultRentGraceDaysAfterDeposit != null)
        'default_rent_grace_days_after_deposit':
            defaultRentGraceDaysAfterDeposit.clamp(0, 30),
      if (rentReminderDaysBeforeDue != null)
        'rent_reminder_days_before_due': rentReminderDaysBeforeDue.clamp(0, 30),
      'updated_at': FieldValue.serverTimestamp(),
    });

    final roomsSnap = await _firestore
        .collection(AppConstants.roomsCollection)
        .where('owner_id', isEqualTo: property.ownerId)
        .get();

    for (final doc in roomsSnap.docs) {
      if (doc.data()['property_id'] != property.id) continue;
      batch.update(doc.reference, {
        'is_public_listed': isPublicListed,
        'show_owner_phone_publicly': showOwnerPhonePublicly,
        'updated_at': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> syncTenantActiveLinks({
    required String uid,
    required String propertyId,
    required String tenancyId,
  }) async {
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'active_property_id': propertyId,
      'active_tenancy_id': tenancyId,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> switchActiveProperty(String ownerId, String propertyId) async {
    await _firestore.collection(AppConstants.usersCollection).doc(ownerId).update({
      'active_property_id': propertyId,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> sendBroadcastAlert({
    required Property property,
    required String title,
    required String message,
  }) async {
    final now = DateTime.now();
    final batch = _firestore.batch();

    final propRef = _firestore
        .collection(AppConstants.propertiesCollection)
        .doc(property.id);
    batch.update(propRef, {
      'active_broadcast_title': title.trim(),
      'active_broadcast_message': message.trim(),
      'active_broadcast_at': Timestamp.fromDate(now),
      'updated_at': FieldValue.serverTimestamp(),
    });

    final logRef =
        _firestore.collection(AppConstants.issuesNoticesCollection).doc();
    final notice = IssueNotice(
      id: logRef.id,
      propertyId: property.id,
      ownerId: property.ownerId,
      type: IssueNoticeType.broadcast,
      title: title.trim(),
      description: message.trim(),
      status: IssueStatus.open,
      billingMonth: AppDateUtils.billingMonthKey(now),
      createdAt: now,
      updatedAt: now,
    );
    batch.set(logRef, notice.toMap());
    await batch.commit();

    await _messaging.queueNotification(
      targetTopic: 'property_${property.id}_tenants',
      title: title.trim(),
      body: message.trim(),
      data: {
        'type': 'broadcast',
        'property_id': property.id,
      },
    );
  }

  Future<void> clearBroadcastAlert(String propertyId) async {
    await _firestore
        .collection(AppConstants.propertiesCollection)
        .doc(propertyId)
        .update({
      'active_broadcast_title': null,
      'active_broadcast_message': null,
      'active_broadcast_at': null,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<int> sendRentPaymentReminders({
    required List<MonthlyBill> bills,
    String? customTitle,
    String? customNote,
  }) async {
    final now = DateTime.now();
    final eligible = bills
        .where(
          (b) =>
              !b.isPaid &&
              b.status != BillStatus.pendingApproval &&
              b.balancePending > 0.01,
        )
        .toList();
    if (eligible.isEmpty) return 0;

    final batch = _firestore.batch();
    final pushTasks = <Future<void>>[];

    for (final bill in eligible) {
      final overdue = bill.overdueDays(now);
      final daysLeft = bill.daysUntilDue(now);
      final monthLabel = AppDateUtils.formatBillingMonth(bill.billingMonth);
      final amountLabel = CurrencyFormatter.format(bill.balancePending);
      final dueLabel = AppDateUtils.formatDate(bill.effectiveDueDate);

      final defaultTitle = overdue > 0
          ? 'Rent Overdue (${overdue}d) — Pay $amountLabel'
          : (daysLeft == 0
              ? 'Rent Due Today — Pay $amountLabel'
              : 'Rent Due in $daysLeft Day(s) — Pay $amountLabel');

      final title = (customTitle != null && customTitle.trim().isNotEmpty)
          ? customTitle.trim()
          : defaultTitle;

      final baseMessage = overdue > 0
          ? 'Owner reminder: Your $monthLabel rent ($amountLabel) was due on $dueLabel. Please pay immediately.'
          : (daysLeft == 0
              ? 'Owner reminder: Today ($dueLabel) is the final day to pay $monthLabel rent ($amountLabel) before overdue starts.'
              : 'Owner reminder: Please pay $monthLabel rent ($amountLabel) within $daysLeft day(s) (by $dueLabel).');

      final message = (customNote != null && customNote.trim().isNotEmpty)
          ? '$baseMessage Note: ${customNote.trim()}'
          : baseMessage;

      final logRef =
          _firestore.collection(AppConstants.issuesNoticesCollection).doc();
      final reminder = IssueNotice(
        id: logRef.id,
        propertyId: bill.propertyId,
        roomId: bill.roomId,
        roomNumber: bill.roomNumber,
        tenancyId: bill.tenancyId,
        ownerId: bill.ownerId,
        tenantUid: bill.tenantUid,
        tenantName: bill.tenantName,
        type: IssueNoticeType.rentReminder,
        title: title,
        description: message,
        status: IssueStatus.open,
        billingMonth: bill.billingMonth,
        createdAt: now,
        updatedAt: now,
      );
      batch.set(logRef, reminder.toMap());

      if (bill.tenantUid != null && bill.tenantUid!.isNotEmpty) {
        pushTasks.add(
          _messaging
              .queueNotification(
                targetUid: bill.tenantUid,
                title: '$title (${bill.roomNumber})',
                body: message,
                data: {
                  'type': 'rent_reminder',
                  'bill_id': bill.id,
                  'tenancy_id': bill.tenancyId,
                },
              )
              .catchError((_) {}),
        );
      }
    }

    await batch.commit();
    if (pushTasks.isNotEmpty) {
      await Future.wait(pushTasks);
    }
    return eligible.length;
  }

  // ---------------------------------------------------------------------------
  // ROOMS
  // ---------------------------------------------------------------------------

  Stream<List<Room>> watchPropertyRooms(String propertyId, {String? ownerId}) {
  final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return _firestore
      .collection(AppConstants.roomsCollection)
      .where('owner_id', isEqualTo: uid)
      .snapshots()
      .map((snap) {
    final list = snap.docs
        .map((d) => Room.fromMap(d.data(), docId: d.id))
        .where((r) => r.propertyId == propertyId)
        .toList();
    list.sort((a, b) => a.roomNumber.compareTo(b.roomNumber));
    return list;
  });
}

  Stream<List<Room>> watchPublicAvailableRooms() {
    return _firestore
        .collection(AppConstants.roomsCollection)
        .where('is_public_listed', isEqualTo: true)
        .where('status', whereIn: [
          RoomStatus.vacant.value,
          RoomStatus.noticeGiven.value,
        ])
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Room.fromMap(d.data(), docId: d.id))
            .toList());
  }

  Future<void> addRoom({
    required Property property,
    required RoomSetupDraft draft,
    List<String> photoUrls = const [],
  }) async {
    final now = DateTime.now();
    final ref = _firestore.collection(AppConstants.roomsCollection).doc();
    final room = Room(
      id: ref.id,
      propertyId: property.id,
      ownerId: property.ownerId,
      roomNumber: draft.roomNumber.trim(),
      category: draft.category,
      monthlyRent: draft.monthlyRent,
      securityDeposit: draft.securityDeposit,
      status: RoomStatus.vacant,
      carpetAreaSqFt: draft.carpetAreaSqFt,
      ratePerSqFt: draft.ratePerSqFt,
      shopFrontage: draft.shopFrontage,
      photoUrls: photoUrls,
      propertyName: property.name,
      city: property.city,
      locality: property.locality,
      isPublicListed: property.isPublicListed,
      showOwnerPhonePublicly: property.showOwnerPhonePublicly,
      ownerPhone: property.ownerPhone,
      updatedAt: now,
    );
    await ref.set(room.toMap());
  }

  Future<void> deleteRoom(Room room) async {
    final batch = _firestore.batch();

    // 1. Delete all monthly bills (and pending fees) linked to this room
    final billsSnap = await _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .where('owner_id', isEqualTo: room.ownerId)
        .get();
    for (final doc in billsSnap.docs) {
      if (doc.data()['room_id'] == room.id) {
        batch.delete(doc.reference);
      }
    }

    // 2. End any mistaken active tenancies linked to this room
    final tenanciesSnap = await _firestore
        .collection(AppConstants.tenanciesCollection)
        .where('owner_id', isEqualTo: room.ownerId)
        .get();
    for (final doc in tenanciesSnap.docs) {
      final data = doc.data();
      final status = data['status'] as String?;
      if (data['room_id'] == room.id &&
          (status == TenancyStatus.active.value ||
              status == TenancyStatus.noticeGiven.value)) {
        batch.update(doc.reference, {
          'status': TenancyStatus.ended.value,
          'move_out_date': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }

    // 3. Decline any pending partial requests for this room
    final partialSnap = await _firestore
        .collection(AppConstants.partialRequestsCollection)
        .where('owner_id', isEqualTo: room.ownerId)
        .get();
    for (final doc in partialSnap.docs) {
      final data = doc.data();
      if (data['room_id'] == room.id &&
          data['status'] == PartialRequestStatus.pending.value) {
        batch.update(doc.reference, {
          'status': PartialRequestStatus.declined.value,
          'owner_remark': 'Room deleted by owner',
          'responded_at': FieldValue.serverTimestamp(),
        });
      }
    }

    // 4. Delete issues and inquiries linked to this room
    final issuesSnap = await _firestore
        .collection(AppConstants.issuesNoticesCollection)
        .where('owner_id', isEqualTo: room.ownerId)
        .get();
    for (final doc in issuesSnap.docs) {
      if (doc.data()['room_id'] == room.id) {
        batch.delete(doc.reference);
      }
    }

    final inquiriesSnap = await _firestore
        .collection(AppConstants.inquiriesCollection)
        .where('owner_id', isEqualTo: room.ownerId)
        .get();
    for (final doc in inquiriesSnap.docs) {
      if (doc.data()['room_id'] == room.id) {
        batch.delete(doc.reference);
      }
    }

    // 5. Delete the room itself
    batch.delete(
      _firestore.collection(AppConstants.roomsCollection).doc(room.id),
    );

    await batch.commit();
  }

  Future<void> deleteBill(MonthlyBill bill) async {
    await _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .doc(bill.id)
        .delete();
  }

  Future<int> clearOrphanedBillsForProperty({
    required String propertyId,
    required String ownerId,
    required Set<String> activeRoomIds,
  }) async {
    final snap = await _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .where('owner_id', isEqualTo: ownerId)
        .get();

    final batch = _firestore.batch();
    var deletedCount = 0;
    for (final doc in snap.docs) {
      final data = doc.data();
      if (data['property_id'] == propertyId &&
          !activeRoomIds.contains(data['room_id'])) {
        batch.delete(doc.reference);
        deletedCount++;
      }
    }
    if (deletedCount > 0) {
      await batch.commit();
    }
    return deletedCount;
  }

  // ---------------------------------------------------------------------------
  // TENANCY ONBOARDING, RULES SIGN-OFF, VACATE & SETTLEMENT
  // ---------------------------------------------------------------------------

  Stream<Tenancy?> watchTenancy(String tenancyId) {
    return _firestore
        .collection(AppConstants.tenanciesCollection)
        .doc(tenancyId)
        .snapshots()
        .map((d) => d.exists && d.data() != null
            ? Tenancy.fromMap(d.data()!, docId: d.id)
            : null);
  }

  Stream<List<Tenancy>> watchOwnerActiveTenancies(String ownerId) {
    return _firestore
        .collection(AppConstants.tenanciesCollection)
        .where('owner_id', isEqualTo: ownerId)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Tenancy.fromMap(d.data(), docId: d.id))
            .where((t) => t.status.isCurrent)
            .toList());
  }

  Stream<Tenancy?> watchActiveTenancyForUser(String uid) {
    return _firestore
        .collection(AppConstants.tenanciesCollection)
        .where('tenant_uid', isEqualTo: uid)
        .where('status', whereIn: [
          TenancyStatus.active.value,
          TenancyStatus.noticeGiven.value,
        ])
        .limit(1)
        .snapshots()
        .map((snap) => snap.docs.isEmpty
            ? null
            : Tenancy.fromMap(snap.docs.first.data(),
                docId: snap.docs.first.id));
  }

  Future<Tenancy> onboardTenant({
    required Property property,
    required Room room,
    required String tenantName,
    required String tenantPhone,
    String? verifiedTenantUid,
    required bool isPreApproved,
    required String nativeAddress,
    required String emergencyContactName,
    required String emergencyContactPhone,
    required DateTime agreementStartDate,
    required DateTime agreementExpiryDate,
    DateTime? moveInDate,
    required int rentDueDay,
    int? firstRentGraceDays,
    required double agreedMonthlyRent,
    required double agreedSecurityDeposit,
    required double openingMeterReading,
    String? idProofUrl,
    String? agreementDocUrl,
    required List<String> moveInPhotoUrls,
    String? businessName,
    String? gstNumber,
    String? shopActLicenseUrl,
    String? sourceInquiryId,
    bool isDepositAlreadyPaid = false,
  }) async {
    final now = DateTime.now();
    final effectiveGraceDays = (firstRentGraceDays ??
            property.defaultRentGraceDaysAfterDeposit)
        .clamp(0, 30);
    final normalizedPhone = AppValidators.normalizePhone(tenantPhone);
    final tenancyRef =
        _firestore.collection(AppConstants.tenanciesCollection).doc();
    final initialDepositStatus = (agreedSecurityDeposit <= 0 || isDepositAlreadyPaid)
        ? DepositPaymentStatus.paid
        : DepositPaymentStatus.unpaid;

    final tenancy = Tenancy(
      id: tenancyRef.id,
      propertyId: property.id,
      roomId: room.id,
      roomNumber: room.roomNumber,
      roomCategory: room.category,
      ownerId: property.ownerId,
      tenantUid: verifiedTenantUid,
      tenantName: tenantName.trim(),
      tenantPhone: normalizedPhone,
      isPhoneOtpVerified: verifiedTenantUid != null,
      isPreApproved: isPreApproved,
      nativeAddress: nativeAddress.trim(),
      emergencyContactName: emergencyContactName.trim(),
      emergencyContactPhone:
          AppValidators.normalizePhone(emergencyContactPhone),
      agreementStartDate: agreementStartDate,
      agreementExpiryDate: agreementExpiryDate,
      moveInDate: moveInDate == null ? null : AppDateUtils.dateOnly(moveInDate),
      rentDueDay: rentDueDay,
      firstRentGraceDays: effectiveGraceDays,
      agreedMonthlyRent: agreedMonthlyRent,
      agreedSecurityDeposit: agreedSecurityDeposit,
      depositStatus: initialDepositStatus,
      depositPaidAmount: isDepositAlreadyPaid ? agreedSecurityDeposit : 0,
      depositVerifiedAt: isDepositAlreadyPaid ? now : null,
      openingMeterReading: openingMeterReading,
      idProofUrl: idProofUrl,
      agreementDocUrl: agreementDocUrl,
      moveInPhotoUrls: moveInPhotoUrls,
      businessName: businessName?.trim(),
      gstNumber: gstNumber?.trim().toUpperCase(),
      shopActLicenseUrl: shopActLicenseUrl,
      status: TenancyStatus.active,
      createdAt: now,
      updatedAt: now,
    );

    final batch = _firestore.batch();
    batch.set(tenancyRef, tenancy.toMap());

    // Update room occupancy
    final roomRef =
        _firestore.collection(AppConstants.roomsCollection).doc(room.id);
    batch.update(roomRef, {
      'status': RoomStatus.due.value,
      'monthly_rent': agreedMonthlyRent,
      'security_deposit': agreedSecurityDeposit,
      'current_tenancy_id': tenancyRef.id,
      'current_tenant_uid': verifiedTenantUid,
      'current_tenant_name': tenancy.tenantName,
      'current_tenant_phone': normalizedPhone,
      'agreement_expiry_date': Timestamp.fromDate(agreementExpiryDate),
      'expected_vacate_date': null,
      'last_meter_reading': openingMeterReading,
      'updated_at': FieldValue.serverTimestamp(),
    });

    // Generate the month's rent bill right away once deposit is paid (or zero deposit).
    // Tenant has `firstRentGraceDays` (e.g. 5 days) after paying deposit to pay rent.
    if (tenancy.hasFirstRentUnlocked(now)) {
      final monthKey = AppDateUtils.billingMonthKey(now);
      final billId = '${tenancyRef.id}_$monthKey';
      final dueDate = tenancy.dueDateForBillingMonth(now.year, now.month);
      final billRef = _firestore
          .collection(AppConstants.monthlyBillsCollection)
          .doc(billId);
      final rate = property.rateForCategory(room.category);

      final initialBill = MonthlyBill(
        id: billId,
        propertyId: property.id,
        roomId: room.id,
        roomNumber: room.roomNumber,
        roomCategory: room.category,
        tenancyId: tenancyRef.id,
        ownerId: property.ownerId,
        tenantUid: verifiedTenantUid,
        tenantName: tenancy.tenantName,
        tenantPhone: normalizedPhone,
        billingMonth: monthKey,
        baseRent: agreedMonthlyRent,
        meterPrevReading: openingMeterReading,
        meterCurrReading: openingMeterReading,
        electricityRatePerUnit: rate,
        lightBillStatus: LightBillStatus.awaitingReading,
        totalPayable: agreedMonthlyRent,
        balancePending: agreedMonthlyRent,
        dueDate: dueDate,
        status: BillStatus.awaitingReading,
        createdAt: now,
        updatedAt: now,
      );
      batch.set(billRef, initialBill.toMap());
    }

    if (sourceInquiryId != null && sourceInquiryId.isNotEmpty) {
      batch.update(
        _firestore
            .collection(AppConstants.inquiriesCollection)
            .doc(sourceInquiryId),
        {
          'status': InquiryStatus.onboarded.value,
          'updated_at': FieldValue.serverTimestamp(),
        },
      );
    }

    await batch.commit();
    return tenancy;
  }

  Future<void> acceptHouseRules(String tenancyId) async {
    await _firestore
        .collection(AppConstants.tenanciesCollection)
        .doc(tenancyId)
        .update({
      'rules_accepted_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> uploadTenantDocument({
    required Tenancy tenancy,
    required TenantDocumentType docType,
    required String fileUrl,
    String? customLabel,
  }) async {
    final now = DateTime.now();
    final currentUid = fb_auth.FirebaseAuth.instance.currentUser?.uid;
    final resolvedUid = tenancy.tenantUid ?? currentUid;
    final title = (customLabel != null && customLabel.trim().isNotEmpty)
        ? customLabel.trim()
        : docType.label;

    final logRef =
        _firestore.collection(AppConstants.issuesNoticesCollection).doc();
    final docRecord = IssueNotice(
      id: logRef.id,
      propertyId: tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: resolvedUid,
      tenantName: tenancy.tenantName,
      type: IssueNoticeType.kycDocument,
      title: title,
      description: docType.value,
      photoUrl: fileUrl,
      status: IssueStatus.resolved,
      billingMonth: AppDateUtils.billingMonthKey(now),
      createdAt: now,
      updatedAt: now,
    );
    await logRef.set(docRecord.toMap());

    // Best-effort sync onto tenancy document too (works once updated rules allow it)
    try {
      final fieldName = switch (docType) {
        TenantDocumentType.aadhaar => 'aadhaar_card_url',
        TenantDocumentType.pan => 'pan_card_url',
        TenantDocumentType.other => 'other_doc_url',
      };
      await _firestore
          .collection(AppConstants.tenanciesCollection)
          .doc(tenancy.id)
          .update({
        fieldName: fileUrl,
        if (docType == TenantDocumentType.aadhaar && tenancy.idProofUrl == null)
          'id_proof_url': fileUrl,
        'updated_at': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    try {
      await _messaging.queueNotification(
        targetUid: tenancy.ownerId,
        title: 'KYC Document Uploaded (${tenancy.roomNumber})',
        body: '${tenancy.tenantName} uploaded $title.',
        data: {'tenancy_id': tenancy.id, 'type': 'kyc_document'},
      );
    } catch (_) {}
  }

  Future<void> submitVacateNotice({
    required Tenancy tenancy,
  }) async {
    final now = DateTime.now();
    final expectedVacateDate =
        now.add(const Duration(days: AppConstants.vacateNoticeDurationDays));
    final batch = _firestore.batch();

    batch.update(
      _firestore.collection(AppConstants.tenanciesCollection).doc(tenancy.id),
      {
        'status': TenancyStatus.noticeGiven.value,
        'vacate_notice_submitted_at': Timestamp.fromDate(now),
        'expected_vacate_date': Timestamp.fromDate(expectedVacateDate),
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    batch.update(
      _firestore.collection(AppConstants.roomsCollection).doc(tenancy.roomId),
      {
        'status': RoomStatus.noticeGiven.value,
        'expected_vacate_date': Timestamp.fromDate(expectedVacateDate),
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    final logRef =
        _firestore.collection(AppConstants.issuesNoticesCollection).doc();
    final noticeLog = IssueNotice(
      id: logRef.id,
      propertyId: tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: tenancy.tenantUid,
      tenantName: tenancy.tenantName,
      type: IssueNoticeType.vacateNotice,
      title: '1-Month Vacate Notice (${tenancy.roomNumber})',
      description:
          'Vacating on ${AppDateUtils.formatDate(expectedVacateDate)}',
      status: IssueStatus.open,
      billingMonth: AppDateUtils.billingMonthKey(now),
      createdAt: now,
      updatedAt: now,
    );
    batch.set(logRef, noticeLog.toMap());
    await batch.commit();

    await _messaging.queueNotification(
      targetUid: tenancy.ownerId,
      title: 'Vacate Notice: Room ${tenancy.roomNumber}',
      body:
          '${tenancy.tenantName} submitted a 1-month vacate notice (Vacating ${AppDateUtils.formatDate(expectedVacateDate)}).',
      data: {'room_id': tenancy.roomId, 'type': 'vacate_notice'},
    );
  }

  Future<ArchivedSettlement> completeMoveOutAndArchive({
    required Tenancy tenancy,
    required double unpaidRent,
    required double finalLightBill,
    required double repairDeductions,
    String? deductionNotes,
    required String uploadedPdfUrl,
  }) async {
    final now = DateTime.now();
    final calc = BillingService.calculateSettlement(
      initialDeposit: tenancy.agreedSecurityDeposit,
      unpaidRent: unpaidRent,
      finalLightBill: finalLightBill,
      repairDeductions: repairDeductions,
    );

    final batch = _firestore.batch();
    final archiveRef =
        _firestore.collection(AppConstants.archivedSettlementsCollection).doc();

    final archive = ArchivedSettlement(
      id: archiveRef.id,
      propertyId: tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      roomCategory: tenancy.roomCategory,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: tenancy.tenantUid,
      tenantName: tenancy.tenantName,
      tenantPhone: tenancy.tenantPhone,
      moveInDate: tenancy.agreementStartDate,
      moveOutDate: now,
      moveOutYear: now.year,
      initialDeposit: tenancy.agreedSecurityDeposit,
      unpaidRent: unpaidRent,
      finalLightBill: finalLightBill,
      repairDeductions: repairDeductions,
      refundableDeposit: calc.refundableDeposit,
      deductionNotes: deductionNotes?.trim(),
      pdfUrl: uploadedPdfUrl,
      createdAt: now,
    );

    batch.set(archiveRef, archive.toMap());

    // Finalize tenancy
    batch.update(
      _firestore.collection(AppConstants.tenanciesCollection).doc(tenancy.id),
      {
        'status': TenancyStatus.ended.value,
        'move_out_date': Timestamp.fromDate(now),
        'unpaid_rent_amount': unpaidRent,
        'final_light_bill_amount': finalLightBill,
        'repair_deduction_amount': repairDeductions,
        'deduction_notes': deductionNotes?.trim(),
        'refundable_deposit_amount': calc.refundableDeposit,
        'settlement_pdf_url': uploadedPdfUrl,
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    // Reset room back to vacant
    batch.update(
      _firestore.collection(AppConstants.roomsCollection).doc(tenancy.roomId),
      {
        'status': RoomStatus.vacant.value,
        'current_tenancy_id': null,
        'current_tenant_uid': null,
        'current_tenant_name': null,
        'current_tenant_phone': null,
        'agreement_expiry_date': null,
        'expected_vacate_date': null,
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    // If deposit covered all deductions, mark the tenancy's open bills settled
    if (calc.refundableDeposit >= 0) {
      final openBillsSnap = await _firestore
          .collection(AppConstants.monthlyBillsCollection)
          .where('owner_id', isEqualTo: tenancy.ownerId)
          .get();
      for (final doc in openBillsSnap.docs) {
        final data = doc.data();
        if (data['tenancy_id'] == tenancy.id &&
            ((data['balance_pending'] as num?)?.toDouble() ?? 0) > 0) {
          final total = (data['total_payable'] as num?)?.toDouble() ?? 0;
          batch.update(doc.reference, {
            'amount_paid': total,
            'balance_pending': 0.0,
            'status': BillStatus.paid.value,
            'verified_at': Timestamp.fromDate(now),
            'payment_note': 'Settled from security deposit at move-out',
            'updated_at': FieldValue.serverTimestamp(),
          });
        }
      }
    }

    await batch.commit();
    return archive;
  }

  // ---------------------------------------------------------------------------
  // BILLING, METER READINGS & PAYMENT VERIFICATION
  // ---------------------------------------------------------------------------

  Stream<List<MonthlyBill>> watchPropertyBills({
    required String propertyId,
    String? ownerId,
  }) {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .where('owner_id', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => MonthlyBill.fromMap(d.data(), docId: d.id))
          .where((b) => b.propertyId == propertyId)
          .toList();
      list.sort((a, b) => b.dueDate.compareTo(a.dueDate));
      return list;
    });
  }

  Stream<List<MonthlyBill>> watchPropertyBillsForMonth({
  required String propertyId,
  required String billingMonth,
  String? ownerId,
}) {
  final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return Stream.value(const []);
  return _firestore
      .collection(AppConstants.monthlyBillsCollection)
      .where('owner_id', isEqualTo: uid)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => MonthlyBill.fromMap(d.data(), docId: d.id))
          .where((b) =>
              b.propertyId == propertyId && b.billingMonth == billingMonth)
          .toList());
}

  Future<({String field, String uid})?> _resolveTenancyScope({
    String? ownerId,
    String? tenantUid,
  }) async {
    if (ownerId != null && ownerId.isNotEmpty) {
      return (field: 'owner_id', uid: ownerId);
    }
    if (tenantUid != null && tenantUid.isNotEmpty) {
      return (field: 'tenant_uid', uid: tenantUid);
    }
    final currentUid = fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null) return null;
    final userSnap = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(currentUid)
        .get();
    final role = UserRole.fromString(userSnap.data()?['role'] as String?);
    return (
      field: role == UserRole.owner ? 'owner_id' : 'tenant_uid',
      uid: currentUid,
    );
  }

  Stream<List<MonthlyBill>> watchTenancyBills(
    String tenancyId, {
    String? ownerId,
    String? tenantUid,
  }) async* {
    final scope = await _resolveTenancyScope(
      ownerId: ownerId,
      tenantUid: tenantUid,
    );
    if (scope == null) {
      yield const [];
      return;
    }
    yield* _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .where(scope.field, isEqualTo: scope.uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => MonthlyBill.fromMap(d.data(), docId: d.id))
          .where((b) => b.tenancyId == tenancyId)
          .toList();
      list.sort((a, b) => b.billingMonth.compareTo(a.billingMonth));
      return list;
    });
  }

  Future<List<MonthlyBill>> fetchTenancyBillsOnce(
    String tenancyId, {
    String? ownerId,
    String? tenantUid,
  }) async {
    final scope = await _resolveTenancyScope(
      ownerId: ownerId,
      tenantUid: tenantUid,
    );
    if (scope == null) return const [];
    final snap = await _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .where(scope.field, isEqualTo: scope.uid)
        .get();
    final list = snap.docs
        .map((d) => MonthlyBill.fromMap(d.data(), docId: d.id))
        .where((b) => b.tenancyId == tenancyId)
        .toList();
    list.sort((a, b) => a.billingMonth.compareTo(b.billingMonth));
    return list;
  }

  Future<void> saveMeterReadingAndUnlockBill({
    required MonthlyBill bill,
    required double prevReading,
    required double currReading,
    required double ratePerUnit,
    required bool isFlatBill,
    double flatBillAmount = 0,
    String? meterPhotoUrl,
  }) async {
    final calc = BillingService.calculateLightBill(
      prevReading: prevReading,
      currReading: currReading,
      ratePerUnit: ratePerUnit,
      isFlatBill: isFlatBill,
      flatBillAmount: flatBillAmount,
    );

    final newTotal = bill.baseRent + bill.carryForwardAmount + calc.amount;
    final newBalance = math.max(0.0, newTotal - bill.amountPaid);
    final nextStatus = newBalance <= 0.01
        ? BillStatus.paid
        : (bill.status == BillStatus.pendingApproval
            ? BillStatus.pendingApproval
            : (bill.amountPaid > 0 ? BillStatus.partial : BillStatus.unpaid));

    final batch = _firestore.batch();
    final billRef = _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .doc(bill.id);

    batch.update(billRef, {
      'meter_prev_reading': prevReading,
      'meter_curr_reading': currReading,
      'units_consumed': calc.unitsConsumed,
      'electricity_rate_per_unit': ratePerUnit,
      'light_bill_amount': calc.amount,
      'is_flat_light_bill': isFlatBill,
      'meter_photo_url': meterPhotoUrl ?? bill.meterPhotoUrl,
      'light_bill_status': LightBillStatus.ready.value,
      'total_payable': newTotal,
      'balance_pending': newBalance,
      'status': nextStatus.value,
      'updated_at': FieldValue.serverTimestamp(),
    });

    batch.update(
      _firestore.collection(AppConstants.roomsCollection).doc(bill.roomId),
      {
        'last_meter_reading': isFlatBill ? prevReading : currReading,
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    await batch.commit();

    if (bill.tenantUid != null && bill.tenantUid!.isNotEmpty) {
      await _messaging.queueNotification(
        targetUid: bill.tenantUid,
        title: 'Rent Bill Ready (${bill.roomNumber})',
        body:
            'Your ${AppDateUtils.formatBillingMonth(bill.billingMonth)} bill of ${CurrencyFormatter.format(newTotal)} is ready. Due by ${AppDateUtils.formatDate(bill.effectiveDueDate)}.',
        data: {'bill_id': bill.id, 'type': 'bill_ready'},
      );
    }
  }

  Future<void> submitTenantPaymentProof({
    required MonthlyBill bill,
    required PaymentMode mode,
    String? screenshotUrl,
    String? note,
  }) async {
    final now = DateTime.now();
    final currentUid = fb_auth.FirebaseAuth.instance.currentUser?.uid;
    final billRef =
        _firestore.collection(AppConstants.monthlyBillsCollection).doc(bill.id);
    final existingBill = await billRef.get();

    if (existingBill.exists) {
      await billRef.update({
        'payment_mode': mode.value,
        'payment_screenshot_url': screenshotUrl,
        'payment_note': note?.trim(),
        'status': BillStatus.pendingApproval.value,
        'paid_at': Timestamp.fromDate(now),
        'updated_at': FieldValue.serverTimestamp(),
      });
    } else {
      final prepared = bill.copyWith(
        tenantUid: bill.tenantUid ?? currentUid,
        paymentMode: mode,
        paymentScreenshotUrl: screenshotUrl,
        paymentNote: note?.trim(),
        status: BillStatus.pendingApproval,
        paidAt: now,
        updatedAt: now,
      );
      await billRef.set(prepared.toMap());
    }

    // Room status sync for older clients/views (non-fatal if restricted by tenant rules)
    try {
      final roomSnap = await _firestore
          .collection(AppConstants.roomsCollection)
          .doc(bill.roomId)
          .get();
      final currentRoomStatus =
          RoomStatus.fromString(roomSnap.data()?['status'] as String?);
      if (currentRoomStatus != RoomStatus.noticeGiven) {
        await roomSnap.reference.update({
          'status': RoomStatus.pendingApproval.value,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}

    try {
      await _messaging.queueNotification(
        targetUid: bill.ownerId,
        title: 'Rent Payment Uploaded (${bill.roomNumber})',
        body:
            '${bill.tenantName} submitted a ${mode.label} rent payment for ${AppDateUtils.formatBillingMonth(bill.billingMonth)}.',
        data: {'bill_id': bill.id, 'type': 'payment_uploaded'},
      );
    } catch (_) {}
  }

  Future<void> submitDepositPaymentProof({
    required Tenancy tenancy,
    required PaymentMode mode,
    String? screenshotUrl,
    String? note,
  }) async {
    final now = DateTime.now();
    await _firestore
        .collection(AppConstants.tenanciesCollection)
        .doc(tenancy.id)
        .update({
      'deposit_payment_mode': mode.value,
      'deposit_payment_screenshot_url': screenshotUrl,
      'deposit_payment_note': note?.trim(),
      'deposit_status': DepositPaymentStatus.pendingApproval.value,
      'deposit_paid_at': Timestamp.fromDate(now),
      'deposit_rejection_reason': null,
      'updated_at': FieldValue.serverTimestamp(),
    });

    // Unlock and pre-create the current month's rent bill immediately after deposit submission.
    try {
      final updatedTenancy = tenancy.copyWith(
        depositStatus: DepositPaymentStatus.pendingApproval,
        depositPaidAt: now,
      );
      await ensureCurrentMonthBillForTenancy(tenancy: updatedTenancy);
    } catch (_) {}

    try {
      await _messaging.queueNotification(
        targetUid: tenancy.ownerId,
        title: 'Security Deposit Paid (${tenancy.roomNumber})',
        body:
            '${tenancy.tenantName} submitted a ${mode.label} security deposit payment proof.',
        data: {'tenancy_id': tenancy.id, 'type': 'deposit_uploaded'},
      );
    } catch (_) {}
  }

  Future<void> verifyDepositPayment({
    required Tenancy tenancy,
    required bool approve,
    double? approvedAmount,
    String? rejectionReason,
  }) async {
    final now = DateTime.now();
    final tenancyRef =
        _firestore.collection(AppConstants.tenanciesCollection).doc(tenancy.id);

    if (approve) {
      final paid = approvedAmount ?? tenancy.depositBalancePending;
      final newTotalPaid = math.min(
        tenancy.agreedSecurityDeposit,
        tenancy.depositPaidAmount + paid,
      );
      final remaining = math.max(0.0, tenancy.agreedSecurityDeposit - newTotalPaid);
      final updatedTenancy = tenancy.copyWith(
        depositPaidAmount: newTotalPaid,
        depositStatus: remaining <= 0.01
            ? DepositPaymentStatus.paid
            : DepositPaymentStatus.unpaid,
        depositVerifiedAt: now,
      );

      final batch = _firestore.batch();
      batch.update(tenancyRef, {
        'deposit_paid_amount': newTotalPaid,
        'deposit_status': remaining <= 0.01
            ? DepositPaymentStatus.paid.value
            : DepositPaymentStatus.unpaid.value,
        'deposit_verified_at': Timestamp.fromDate(now),
        'deposit_rejection_reason': null,
        'updated_at': FieldValue.serverTimestamp(),
      });
      if (remaining <= 0.01) {
        final roomRef = _firestore
            .collection(AppConstants.roomsCollection)
            .doc(tenancy.roomId);
        final roomSnap = await roomRef.get();
        final currentStatus =
            RoomStatus.fromString(roomSnap.data()?['status'] as String?);
        if (currentStatus != RoomStatus.noticeGiven) {
          batch.update(roomRef, {
            'status': RoomStatus.due.value,
            'updated_at': FieldValue.serverTimestamp(),
          });
        }

        // Open this month's rent right away so tenant can pay within X days of deposit
        // and owner immediately sees rent pending for this tenant.
        final monthKey = AppDateUtils.billingMonthKey(now);
        final billId = '${tenancy.id}_$monthKey';
        final dueDate = updatedTenancy.dueDateForBillingMonth(now.year, now.month);
        final billRef = _firestore
            .collection(AppConstants.monthlyBillsCollection)
            .doc(billId);
        final existingBill = await billRef.get();
        if (!existingBill.exists) {
          final propSnap = await _firestore
              .collection(AppConstants.propertiesCollection)
              .doc(tenancy.propertyId)
              .get();
          final propData = propSnap.data();
          final prop = propData == null
              ? null
              : Property.fromMap(propData, docId: propSnap.id);
          final rate = prop?.rateForCategory(tenancy.roomCategory) ?? 9;
          final bill = MonthlyBill(
            id: billId,
            propertyId: tenancy.propertyId,
            roomId: tenancy.roomId,
            roomNumber: tenancy.roomNumber,
            roomCategory: tenancy.roomCategory,
            tenancyId: tenancy.id,
            ownerId: tenancy.ownerId,
            tenantUid: tenancy.tenantUid,
            tenantName: tenancy.tenantName,
            tenantPhone: tenancy.tenantPhone,
            billingMonth: monthKey,
            baseRent: tenancy.agreedMonthlyRent,
            meterPrevReading: tenancy.openingMeterReading,
            meterCurrReading: tenancy.openingMeterReading,
            electricityRatePerUnit: rate,
            lightBillStatus: LightBillStatus.awaitingReading,
            totalPayable: tenancy.agreedMonthlyRent,
            balancePending: tenancy.agreedMonthlyRent,
            dueDate: dueDate,
            status: BillStatus.awaitingReading,
            createdAt: now,
            updatedAt: now,
          );
          batch.set(billRef, bill.toMap());
        } else {
          final existingParsed = MonthlyBill.fromMap(
            existingBill.data()!,
            docId: existingBill.id,
          );
          if (!existingParsed.isPaid && existingParsed.amountPaid == 0) {
            batch.update(billRef, {
              'due_date': Timestamp.fromDate(dueDate),
              'updated_at': FieldValue.serverTimestamp(),
            });
          }
        }
      }
      await batch.commit();
    } else {
      await tenancyRef.update({
        'deposit_status': DepositPaymentStatus.rejected.value,
        'deposit_rejection_reason':
            rejectionReason?.trim() ?? 'Deposit payment proof rejected',
        'updated_at': FieldValue.serverTimestamp(),
      });
    }

    if (tenancy.tenantUid != null && tenancy.tenantUid!.isNotEmpty) {
      try {
        final dueDate = tenancy
            .copyWith(
              depositStatus: DepositPaymentStatus.paid,
              depositPaidAmount: tenancy.agreedSecurityDeposit,
              depositVerifiedAt: now,
            )
            .dueDateForBillingMonth(now.year, now.month);
        await _messaging.queueNotification(
          targetUid: tenancy.tenantUid,
          title: approve
              ? 'Deposit Verified (${tenancy.roomNumber})'
              : 'Deposit Proof Rejected (${tenancy.roomNumber})',
          body: approve
              ? 'Security deposit verified! Please pay ${AppDateUtils.formatBillingMonth(AppDateUtils.billingMonthKey(now))} rent within ${tenancy.firstRentGraceDays} day(s) (by ${AppDateUtils.formatDate(dueDate)}).'
              : 'Reason: ${rejectionReason ?? 'Please re-submit your deposit receipt.'}',
          data: {'tenancy_id': tenancy.id, 'type': 'deposit_verified'},
        );
      } catch (_) {}
    }
  }

  Future<void> updateFirstRentGraceDays({
    required Tenancy tenancy,
    required int graceDays,
    MonthlyBill? currentBill,
  }) async {
    final clamped = graceDays.clamp(0, 30);
    final updatedTenancy = tenancy.copyWith(firstRentGraceDays: clamped);
    final anchor = updatedTenancy.depositPaidAnchorDate ??
        updatedTenancy.agreementStartDate;
    final newDue = updatedTenancy.firstRentDueDate;

    final batch = _firestore.batch();
    batch.update(
      _firestore.collection(AppConstants.tenanciesCollection).doc(tenancy.id),
      {
        'first_rent_grace_days': clamped,
        'updated_at': FieldValue.serverTimestamp(),
      },
    );

    if (currentBill != null &&
        currentBill.billingMonth == AppDateUtils.billingMonthKey(anchor) &&
        !currentBill.isPaid) {
      batch.update(
        _firestore
            .collection(AppConstants.monthlyBillsCollection)
            .doc(currentBill.id),
        {
          'due_date': Timestamp.fromDate(newDue),
          'updated_at': FieldValue.serverTimestamp(),
        },
      );

      final isLate = AppDateUtils.daysOverdue(newDue) > 0;
      final roomRef = _firestore
          .collection(AppConstants.roomsCollection)
          .doc(tenancy.roomId);
      final roomSnap = await roomRef.get();
      final roomStatus =
          RoomStatus.fromString(roomSnap.data()?['status'] as String?);
      if (roomStatus != RoomStatus.noticeGiven &&
          currentBill.status != BillStatus.pendingApproval) {
        batch.update(roomRef, {
          'status': isLate ? RoomStatus.overdue.value : RoomStatus.due.value,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();
  }

  Future<void> ensureCurrentMonthBillForTenancy({
    Property? property,
    required Tenancy tenancy,
  }) async {
    final now = DateTime.now();
    if (!tenancy.hasFirstRentUnlocked(now)) return;

    final currentUid = fb_auth.FirebaseAuth.instance.currentUser?.uid;
    final resolvedTenantUid = tenancy.tenantUid ??
        (currentUid != tenancy.ownerId ? currentUid : null);

    final monthKey = AppDateUtils.billingMonthKey(now);
    final billId = '${tenancy.id}_$monthKey';
    final billRef = _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .doc(billId);
    final existing = await billRef.get();
    final dueDate = tenancy.dueDateForBillingMonth(now.year, now.month);
    if (existing.exists) {
      if (existing.data() != null) {
        final parsed = MonthlyBill.fromMap(existing.data()!, docId: existing.id);
        final anchor =
            tenancy.depositPaidAnchorDate ?? tenancy.agreementStartDate;
        if (currentUid == tenancy.ownerId &&
            parsed.billingMonth == AppDateUtils.billingMonthKey(anchor) &&
            !parsed.isPaid &&
            parsed.amountPaid == 0 &&
            parsed.extendedDueDate == null &&
            parsed.status != BillStatus.pendingApproval &&
            AppDateUtils.dateOnly(parsed.dueDate) !=
                AppDateUtils.dateOnly(dueDate)) {
          await billRef.update({
            'due_date': Timestamp.fromDate(dueDate),
            'updated_at': FieldValue.serverTimestamp(),
          });
        } else if (resolvedTenantUid != null && parsed.tenantUid == null) {
          await billRef.update({'tenant_uid': resolvedTenantUid});
        }
      }
      return;
    }

    final rate = property?.rateForCategory(tenancy.roomCategory) ?? 9.0;

    final bill = MonthlyBill(
      id: billId,
      propertyId: property?.id ?? tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      roomCategory: tenancy.roomCategory,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: resolvedTenantUid,
      tenantName: tenancy.tenantName,
      tenantPhone: tenancy.tenantPhone,
      billingMonth: monthKey,
      baseRent: tenancy.agreedMonthlyRent,
      meterPrevReading: tenancy.openingMeterReading,
      meterCurrReading: tenancy.openingMeterReading,
      electricityRatePerUnit: rate,
      lightBillStatus: LightBillStatus.awaitingReading,
      totalPayable: tenancy.agreedMonthlyRent,
      balancePending: tenancy.agreedMonthlyRent,
      dueDate: dueDate,
      status: BillStatus.awaitingReading,
      createdAt: now,
      updatedAt: now,
    );
    await billRef.set(bill.toMap());
  }

  Future<void> verifyTenantPayment({
    required MonthlyBill bill,
    required bool approve,
    double? approvedAmount,
    String? rejectionReason,
  }) async {
    final now = DateTime.now();
    final batch = _firestore.batch();
    final billRef = _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .doc(bill.id);
    final roomRef =
        _firestore.collection(AppConstants.roomsCollection).doc(bill.roomId);
    final roomSnap = await roomRef.get();
    final currentRoomStatus =
        RoomStatus.fromString(roomSnap.data()?['status'] as String?);

    if (approve) {
      final paid = approvedAmount ?? bill.balancePending;
      final newTotalPaid = math.min(bill.totalPayable, bill.amountPaid + paid);
      final newBalance = math.max(0.0, bill.totalPayable - newTotalPaid);
      final nextBillStatus =
          newBalance <= 0.01 ? BillStatus.paid : BillStatus.partial;

      batch.update(billRef, {
        'amount_paid': newTotalPaid,
        'balance_pending': newBalance,
        'status': nextBillStatus.value,
        'verified_at': Timestamp.fromDate(now),
        'rejection_reason': null,
        'updated_at': FieldValue.serverTimestamp(),
      });

      if (currentRoomStatus != RoomStatus.noticeGiven) {
        batch.update(roomRef, {
          'status': newBalance <= 0.01
              ? RoomStatus.paid.value
              : RoomStatus.due.value,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    } else {
      batch.update(billRef, {
        'status': BillStatus.rejected.value,
        'rejection_reason': rejectionReason?.trim() ?? 'Payment proof rejected',
        'updated_at': FieldValue.serverTimestamp(),
      });

      if (currentRoomStatus != RoomStatus.noticeGiven) {
        final isLate = AppDateUtils.daysOverdue(bill.effectiveDueDate) > 0;
        batch.update(roomRef, {
          'status': isLate ? RoomStatus.overdue.value : RoomStatus.due.value,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();

    if (bill.tenantUid != null && bill.tenantUid!.isNotEmpty) {
      await _messaging.queueNotification(
        targetUid: bill.tenantUid,
        title: approve
            ? 'Payment Approved (${bill.roomNumber})'
            : 'Payment Proof Rejected (${bill.roomNumber})',
        body: approve
            ? 'Your rent payment for ${AppDateUtils.formatBillingMonth(bill.billingMonth)} has been verified.'
            : 'Reason: ${rejectionReason ?? 'Please re-upload a clear payment screenshot.'}',
        data: {'bill_id': bill.id, 'type': 'payment_verified'},
      );
    }
  }

  // ---------------------------------------------------------------------------
  // 5-10 DAY ADVANCE PARTIAL PAYMENT EXTENSION REQUESTS
  // ---------------------------------------------------------------------------

  Stream<List<PartialRequest>> watchPropertyPartialRequests(
    String propertyId, {
    String? billingMonth,
    String? ownerId,
  }) {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _firestore
        .collection(AppConstants.partialRequestsCollection)
        .where('owner_id', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => PartialRequest.fromMap(d.data(), docId: d.id))
          .where((r) =>
              r.propertyId == propertyId &&
              (billingMonth == null || r.billingMonth == billingMonth))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<PartialRequest>> watchTenantPartialRequests(
    String tenancyId, {
    String? ownerId,
    String? tenantUid,
  }) async* {
    final scope = await _resolveTenancyScope(
      ownerId: ownerId,
      tenantUid: tenantUid,
    );
    if (scope == null) {
      yield const [];
      return;
    }
    yield* _firestore
        .collection(AppConstants.partialRequestsCollection)
        .where(scope.field, isEqualTo: scope.uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => PartialRequest.fromMap(d.data(), docId: d.id))
          .where((r) => r.tenancyId == tenancyId)
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> submitPartialPaymentRequest({
    required MonthlyBill bill,
    required double proposedPartialAmount,
    required ExtensionOption requestedOption,
    required String reason,
  }) async {
    if (!bill.canRequestPartialExtension()) {
      throw StateError(
        'Partial payment requests can only be submitted at least 5 days before the due date.',
      );
    }
    final now = DateTime.now();
    final ref =
        _firestore.collection(AppConstants.partialRequestsCollection).doc();
    final remaining = math.max(0.0, bill.totalPayable - proposedPartialAmount);

    final req = PartialRequest(
      id: ref.id,
      propertyId: bill.propertyId,
      roomId: bill.roomId,
      roomNumber: bill.roomNumber,
      tenancyId: bill.tenancyId,
      billId: bill.id,
      billingMonth: bill.billingMonth,
      ownerId: bill.ownerId,
      tenantUid: bill.tenantUid,
      tenantName: bill.tenantName,
      proposedPartialAmount: proposedPartialAmount,
      remainingBalance: remaining,
      requestedExtensionOption: requestedOption,
      reason: reason.trim(),
      status: PartialRequestStatus.pending,
      originalDueDate: bill.dueDate,
      createdAt: now,
    );

    await ref.set(req.toMap());

    await _messaging.queueNotification(
      targetUid: bill.ownerId,
      title: 'Partial Payment Request (${bill.roomNumber})',
      body:
          '${bill.tenantName} requested ${requestedOption.label} for remaining ${CurrencyFormatter.format(remaining)}.',
      data: {'request_id': ref.id, 'type': 'partial_request'},
    );
  }

  Future<void> respondToPartialRequest({
    required PartialRequest request,
    required bool approve,
    ExtensionOption? modifiedOption,
    String? ownerRemark,
  }) async {
    final now = DateTime.now();
    final batch = _firestore.batch();
    final reqRef = _firestore
        .collection(AppConstants.partialRequestsCollection)
        .doc(request.id);

    if (!approve) {
      batch.update(reqRef, {
        'status': PartialRequestStatus.declined.value,
        'owner_remark': ownerRemark?.trim(),
        'responded_at': Timestamp.fromDate(now),
      });
      await batch.commit();

      if (request.tenantUid != null) {
        await _messaging.queueNotification(
          targetUid: request.tenantUid,
          title: 'Partial Request Declined (${request.roomNumber})',
          body: ownerRemark ?? 'Full rent is due on ${AppDateUtils.formatDate(request.originalDueDate)}.',
        );
      }
      return;
    }

    final finalOption = modifiedOption ?? request.requestedExtensionOption;
    final isModified = modifiedOption != null &&
        modifiedOption != request.requestedExtensionOption;

    DateTime? extendedDueDate;
    if (finalOption == ExtensionOption.carryForward) {
      // Shift overdue check to next month's due cycle
      final nextMonth = DateTime(
        request.originalDueDate.year,
        request.originalDueDate.month + 1,
        request.originalDueDate.day,
        23,
        59,
        59,
      );
      extendedDueDate = nextMonth;
    } else {
      extendedDueDate = AppDateUtils.computeExtendedDueDate(
        originalDueDate: request.originalDueDate,
        option: finalOption,
      );
    }

    batch.update(reqRef, {
      'status': isModified
          ? PartialRequestStatus.modifiedApproved.value
          : PartialRequestStatus.approved.value,
      'approved_extension_option': finalOption.value,
      'approved_extended_due_date':
          extendedDueDate == null ? null : Timestamp.fromDate(extendedDueDate),
      'owner_remark': ownerRemark?.trim(),
      'responded_at': Timestamp.fromDate(now),
    });

    if (extendedDueDate != null) {
      batch.update(
        _firestore
            .collection(AppConstants.monthlyBillsCollection)
            .doc(request.billId),
        {
          'extended_due_date': Timestamp.fromDate(extendedDueDate),
          'updated_at': FieldValue.serverTimestamp(),
        },
      );
    }

    await batch.commit();

    if (request.tenantUid != null) {
      await _messaging.queueNotification(
        targetUid: request.tenantUid,
        title: 'Extension Approved (${request.roomNumber})',
        body:
            'Approved plan: ${finalOption.label}. New due date: ${AppDateUtils.formatDate(extendedDueDate)}.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // HOUSE RULES & REGULATIONS
  // ---------------------------------------------------------------------------

  Stream<List<PropertyRule>> watchPropertyRules(String propertyId) {
    return _firestore
        .collection(AppConstants.propertyRulesCollection)
        .where('property_id', isEqualTo: propertyId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => PropertyRule.fromMap(d.data(), docId: d.id))
          .where((r) => r.isActive)
          .toList();
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    });
  }

  Future<void> savePropertyRule({
    String? ruleId,
    required String propertyId,
    required String ownerId,
    required String title,
    required String description,
    required RuleTargetScope targetScope,
    int sortOrder = 0,
  }) async {
    final now = DateTime.now();
    final ref = ruleId == null
        ? _firestore.collection(AppConstants.propertyRulesCollection).doc()
        : _firestore
            .collection(AppConstants.propertyRulesCollection)
            .doc(ruleId);
    final rule = PropertyRule(
      id: ref.id,
      propertyId: propertyId,
      ownerId: ownerId,
      title: title.trim(),
      description: description.trim(),
      targetScope: targetScope,
      sortOrder: sortOrder,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );
    await ref.set(rule.toMap(), SetOptions(merge: true));
  }

  Future<void> deletePropertyRule(String ruleId) async {
    await _firestore
        .collection(AppConstants.propertyRulesCollection)
        .doc(ruleId)
        .delete();
  }

  // ---------------------------------------------------------------------------
  // ISSUES, MAINTENANCE COMPLAINTS & BROADCAST LOGS
  // ---------------------------------------------------------------------------

  Stream<List<IssueNotice>> watchPropertyIssues(
    String propertyId, {
    String? billingMonth,
    String? ownerId,
  }) {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _firestore
        .collection(AppConstants.issuesNoticesCollection)
        .where('owner_id', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => IssueNotice.fromMap(d.data(), docId: d.id))
          .where((e) =>
              e.propertyId == propertyId &&
              (billingMonth == null || e.billingMonth == billingMonth))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<IssueNotice>> watchTenantIssues(
    String tenancyId, {
    String? ownerId,
    String? tenantUid,
  }) async* {
    final scope = await _resolveTenancyScope(
      ownerId: ownerId,
      tenantUid: tenantUid,
    );
    if (scope == null) {
      yield const [];
      return;
    }
    yield* _firestore
        .collection(AppConstants.issuesNoticesCollection)
        .where(scope.field, isEqualTo: scope.uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => IssueNotice.fromMap(d.data(), docId: d.id))
          .where((e) => e.tenancyId == tenancyId)
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> submitIssueComplaint({
    required Tenancy tenancy,
    required IssueCategory category,
    required String title,
    required String description,
    String? photoUrl,
  }) async {
    final now = DateTime.now();
    final ref =
        _firestore.collection(AppConstants.issuesNoticesCollection).doc();
    final issue = IssueNotice(
      id: ref.id,
      propertyId: tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: tenancy.tenantUid,
      tenantName: tenancy.tenantName,
      type: IssueNoticeType.issue,
      issueCategory: category,
      title: title.trim(),
      description: description.trim(),
      photoUrl: photoUrl,
      status: IssueStatus.open,
      billingMonth: AppDateUtils.billingMonthKey(now),
      createdAt: now,
      updatedAt: now,
    );
    await ref.set(issue.toMap());

    await _messaging.queueNotification(
      targetUid: tenancy.ownerId,
      title: 'New ${category.label} Issue (${tenancy.roomNumber})',
      body: '${tenancy.tenantName}: $title',
      data: {'issue_id': ref.id, 'type': 'issue'},
    );
  }

  Future<void> updateIssueStatus({
    required IssueNotice issue,
    required IssueStatus newStatus,
    String? ownerResponse,
  }) async {
    final now = DateTime.now();
    await _firestore
        .collection(AppConstants.issuesNoticesCollection)
        .doc(issue.id)
        .update({
      'status': newStatus.value,
      'owner_response': ownerResponse?.trim() ?? issue.ownerResponse,
      'resolved_at':
          newStatus == IssueStatus.resolved ? Timestamp.fromDate(now) : null,
      'updated_at': FieldValue.serverTimestamp(),
    });

    if (issue.tenantUid != null && issue.tenantUid!.isNotEmpty) {
      await _messaging.queueNotification(
        targetUid: issue.tenantUid,
        title: 'Issue Updated (${issue.roomNumber})',
        body: '${issue.title} is now ${newStatus.label}.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // PUBLIC INQUIRIES & ARCHIVED SETTLEMENTS
  // ---------------------------------------------------------------------------

  Stream<List<Inquiry>> watchOwnerInquiries(String ownerId) {
    return _firestore
        .collection(AppConstants.inquiriesCollection)
        .where('owner_id', isEqualTo: ownerId)
        .snapshots()
        .map((snap) {
      final list =
          snap.docs.map((d) => Inquiry.fromMap(d.data(), docId: d.id)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<Inquiry>> watchSeekerInquiries(String seekerUid) {
    return _firestore
        .collection(AppConstants.inquiriesCollection)
        .where('seeker_uid', isEqualTo: seekerUid)
        .snapshots()
        .map((snap) {
      final list =
          snap.docs.map((d) => Inquiry.fromMap(d.data(), docId: d.id)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> submitVisitInquiry({
    required Room room,
    String? seekerUid,
    required String seekerName,
    required String seekerPhone,
    DateTime? preferredMoveInDate,
    String? message,
    String? shopName,
    String? gstNumber,
  }) async {
    final now = DateTime.now();
    final ref = _firestore.collection(AppConstants.inquiriesCollection).doc();
    final inquiry = Inquiry(
      id: ref.id,
      propertyId: room.propertyId,
      propertyName: room.propertyName,
      roomId: room.id,
      roomNumber: room.roomNumber,
      roomCategory: room.category,
      ownerId: room.ownerId,
      seekerUid: seekerUid,
      seekerName: seekerName.trim(),
      seekerPhone: AppValidators.normalizePhone(seekerPhone),
      preferredMoveInDate: preferredMoveInDate,
      message: message?.trim(),
      shopName: shopName?.trim(),
      gstNumber: gstNumber?.trim().toUpperCase(),
      status: InquiryStatus.newInquiry,
      createdAt: now,
      updatedAt: now,
    );
    await ref.set(inquiry.toMap());

    try {
      await _messaging.queueNotification(
        targetUid: room.ownerId,
        title: 'New Visit Inquiry: ${room.roomNumber}',
        body:
            '$seekerName is interested in ${room.category.value} (${room.propertyName}).',
        data: {'inquiry_id': ref.id, 'type': 'inquiry'},
      );
    } catch (_) {
      // Non-fatal: inquiry is already saved in Firestore for owner inbox & alerts.
    }
  }

  Future<void> updateInquiryStatus(String inquiryId, InquiryStatus status) async {
    await _firestore
        .collection(AppConstants.inquiriesCollection)
        .doc(inquiryId)
        .update({
      'status': status.value,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<ArchivedSettlement>> watchArchivedSettlements(
    String propertyId, {
    String? ownerId,
  }) {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Stream.value(const []);
    return _firestore
        .collection(AppConstants.archivedSettlementsCollection)
        .where('owner_id', isEqualTo: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => ArchivedSettlement.fromMap(d.data(), docId: d.id))
          .where((s) => s.propertyId == propertyId)
          .toList();
      list.sort((a, b) => b.moveOutDate.compareTo(a.moveOutDate));
      return list;
    });
  }

  Future<List<PartialRequest>> fetchPartialRequestsForMonth({
    required String propertyId,
    required String billingMonth,
    String? ownerId,
  }) async {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const [];
    final snap = await _firestore
        .collection(AppConstants.partialRequestsCollection)
        .where('owner_id', isEqualTo: uid)
        .get();
    return snap.docs
        .map((d) => PartialRequest.fromMap(d.data(), docId: d.id))
        .where((r) =>
            r.propertyId == propertyId && r.billingMonth == billingMonth)
        .toList();
  }

  Future<List<IssueNotice>> fetchIssuesForMonth({
    required String propertyId,
    required String billingMonth,
    String? ownerId,
  }) async {
    final uid = ownerId ?? fb_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const [];
    final snap = await _firestore
        .collection(AppConstants.issuesNoticesCollection)
        .where('owner_id', isEqualTo: uid)
        .get();
    return snap.docs
        .map((d) => IssueNotice.fromMap(d.data(), docId: d.id))
        .where((i) =>
            i.propertyId == propertyId && i.billingMonth == billingMonth)
        .toList();
  }
}

// Helper extension for PDF storage upload from services
extension StorageUploadHelpers on Uint8List {
  String get formattedSizeKb => '${(lengthInBytes / 1024).toStringAsFixed(1)} KB';
}
