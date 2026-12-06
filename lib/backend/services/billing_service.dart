import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/monthly_bill_model.dart';
import '../models/partial_request_model.dart';
import '../models/property_model.dart';
import '../models/room_model.dart';
import '../models/tenancy_model.dart';
import '../constants/app_constants.dart';
import '../constants/enums.dart';
import '../utils/date_utils.dart';

class LightBillCalculation {
  const LightBillCalculation({
    required this.unitsConsumed,
    required this.amount,
  });

  final double unitsConsumed;
  final double amount;
}

class DepositSettlementCalculation {
  const DepositSettlementCalculation({
    required this.initialDeposit,
    required this.unpaidRent,
    required this.finalLightBill,
    required this.repairDeductions,
    required this.totalDeductions,
    required this.refundableDeposit,
  });

  final double initialDeposit;
  final double unpaidRent;
  final double finalLightBill;
  final double repairDeductions;
  final double totalDeductions;
  final double refundableDeposit;
}

class BillingService {
  BillingService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static LightBillCalculation calculateLightBill({
    required double prevReading,
    required double currReading,
    required double ratePerUnit,
    bool isFlatBill = false,
    double flatBillAmount = 0,
  }) {
    final units = math.max(0.0, currReading - prevReading);
    if (isFlatBill) {
      return LightBillCalculation(
        unitsConsumed: units,
        amount: math.max(0.0, flatBillAmount),
      );
    }
    return LightBillCalculation(
      unitsConsumed: units,
      amount: units * ratePerUnit,
    );
  }

  static DepositSettlementCalculation calculateSettlement({
    required double initialDeposit,
    required double unpaidRent,
    required double finalLightBill,
    required double repairDeductions,
  }) {
    final deductions = unpaidRent + finalLightBill + repairDeductions;
    return DepositSettlementCalculation(
      initialDeposit: initialDeposit,
      unpaidRent: unpaidRent,
      finalLightBill: finalLightBill,
      repairDeductions: repairDeductions,
      totalDeductions: deductions,
      refundableDeposit: initialDeposit - deductions,
    );
  }

  static bool isPrematureFirstCycleBill(
    MonthlyBill bill,
    Tenancy? tenancy, [
    DateTime? now,
  ]) {
    if (tenancy == null) return false;
    if (tenancy.hasFirstRentUnlocked(now)) return false;
    return bill.amountPaid == 0 &&
        bill.lightBillAmount == 0 &&
        !bill.isPaid &&
        bill.status != BillStatus.pendingApproval;
  }

  static MonthlyBill? selectActiveBillForTenancy(
    Tenancy? tenancy,
    List<MonthlyBill> tenancyBills, [
    DateTime? now,
  ]) {
    final valid = tenancyBills
        .where((b) => !isPrematureFirstCycleBill(b, tenancy, now))
        .toList();
    if (valid.isEmpty) return null;

    final monthKey = AppDateUtils.billingMonthKey(now ?? DateTime.now());
    final currentMonthBill = valid.cast<MonthlyBill?>().firstWhere(
          (b) => b?.billingMonth == monthKey,
          orElse: () => null,
        );
    if (currentMonthBill != null) {
      if (currentMonthBill.balancePending > 0.01) return currentMonthBill;
      final earlierUnpaid = valid
          .where((b) => !b.isPaid && b.balancePending > 0.01)
          .toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
      return earlierUnpaid.isNotEmpty ? earlierUnpaid.first : currentMonthBill;
    }

    final earlierUnpaid = valid
        .where((b) => !b.isPaid && b.balancePending > 0.01)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    if (earlierUnpaid.isNotEmpty) return earlierUnpaid.first;
    return valid.first;
  }

  static RoomStatus computeEffectiveRoomStatus(
    Room room,
    MonthlyBill? currentBill, [
    DateTime? now,
  ]) {
    if (room.status == RoomStatus.vacant) return RoomStatus.vacant;
    if (room.status == RoomStatus.noticeGiven) return RoomStatus.noticeGiven;
    if (currentBill == null) return room.status;

    if (currentBill.isPaid) return RoomStatus.paid;
    if (currentBill.status == BillStatus.pendingApproval) {
      return RoomStatus.pendingApproval;
    }
    if (currentBill.isOverdue(now)) return RoomStatus.overdue;
    return RoomStatus.due;
  }

  /// Returns true when an unpaid bill (not awaiting verification) falls within
  /// [daysBeforeDue] days before its effective due date (e.g. 5 days before
  /// due), including bills that are already overdue.
  static bool isBillEligibleForReminder(
    MonthlyBill bill, {
    int daysBeforeDue = AppConstants.defaultRentReminderDaysBeforeDue,
    DateTime? now,
  }) {
    if (bill.isPaid || bill.status == BillStatus.pendingApproval) {
      return false;
    }
    if (bill.balancePending <= 0.01) return false;
    return bill.daysUntilDue(now) <= daysBeforeDue;
  }

  /// Idempotently generates monthly bills on/after the 1st of the month
  /// for all active rooms in [property] when not yet created by Cloud Functions.
  Future<void> ensureCurrentMonthBillsForProperty({
    required Property property,
    required List<Room> rooms,
    DateTime? referenceDate,
  }) async {
    final now = referenceDate ?? DateTime.now();
    final monthKey = AppDateUtils.billingMonthKey(now);

    for (final room in rooms) {
      if (room.isVacant || room.currentTenancyId == null) continue;
      final tenancyId = room.currentTenancyId!;
      final billId = '${tenancyId}_$monthKey';
      final billRef = _firestore
          .collection(AppConstants.monthlyBillsCollection)
          .doc(billId);

      final tenancySnap = await _firestore
          .collection(AppConstants.tenanciesCollection)
          .doc(tenancyId)
          .get();
      if (!tenancySnap.exists || tenancySnap.data() == null) continue;
      final tenancy = Tenancy.fromMap(tenancySnap.data()!, docId: tenancySnap.id);
      if (!tenancy.status.isCurrent) continue;
      if (!tenancy.hasFirstRentUnlocked(now)) continue;

      final existing = await billRef.get();
      if (existing.exists) {
        if (existing.data() != null) {
          final parsed = MonthlyBill.fromMap(existing.data()!, docId: existing.id);
          final anchor =
              tenancy.depositPaidAnchorDate ?? tenancy.agreementStartDate;
          final expectedDue = tenancy.dueDateForBillingMonth(now.year, now.month);
          if (parsed.billingMonth == AppDateUtils.billingMonthKey(anchor) &&
              !parsed.isPaid &&
              parsed.amountPaid == 0 &&
              parsed.extendedDueDate == null &&
              parsed.status != BillStatus.pendingApproval &&
              AppDateUtils.dateOnly(parsed.dueDate) !=
                  AppDateUtils.dateOnly(expectedDue)) {
            await billRef.update({
              'due_date': Timestamp.fromDate(expectedDue),
              'updated_at': FieldValue.serverTimestamp(),
            });
          }
        }
        continue;
      }

      // Check previous month's approved carry-forward partial balance
      final prevMonthDate = DateTime(now.year, now.month - 1, 1);
      final prevBillId = '${tenancyId}_${AppDateUtils.billingMonthKey(prevMonthDate)}';
      final carryForward = await _findCarryForwardBalanceForBillId(
        prevBillId: prevBillId,
        ownerId: property.ownerId,
      );

      final rate = property.rateForCategory(room.category);
      final dueDate = tenancy.dueDateForBillingMonth(now.year, now.month);
      final totalPayable = tenancy.agreedMonthlyRent + carryForward;

      final bill = MonthlyBill(
        id: billId,
        propertyId: property.id,
        roomId: room.id,
        roomNumber: room.roomNumber,
        roomCategory: room.category,
        tenancyId: tenancyId,
        ownerId: property.ownerId,
        tenantUid: tenancy.tenantUid,
        tenantName: tenancy.tenantName,
        tenantPhone: tenancy.tenantPhone,
        billingMonth: monthKey,
        baseRent: tenancy.agreedMonthlyRent,
        carryForwardAmount: carryForward,
        meterPrevReading: room.lastMeterReading,
        meterCurrReading: room.lastMeterReading,
        unitsConsumed: 0,
        electricityRatePerUnit: rate,
        lightBillAmount: 0,
        lightBillStatus: LightBillStatus.awaitingReading,
        totalPayable: totalPayable,
        amountPaid: 0,
        balancePending: totalPayable,
        dueDate: dueDate,
        status: BillStatus.awaitingReading,
        createdAt: now,
        updatedAt: now,
      );

      final batch = _firestore.batch();
      batch.set(billRef, bill.toMap());
      if (room.status == RoomStatus.paid) {
        batch.update(
          _firestore.collection(AppConstants.roomsCollection).doc(room.id),
          {
            'status': RoomStatus.due.value,
            'updated_at': FieldValue.serverTimestamp(),
          },
        );
      }
      await batch.commit();
    }
  }

  Future<double> _findCarryForwardBalanceForBillId({
    required String prevBillId,
    required String ownerId,
  }) async {

    final prevBillSnap = await _firestore
        .collection(AppConstants.monthlyBillsCollection)
        .doc(prevBillId)
        .get();
    if (!prevBillSnap.exists || prevBillSnap.data() == null) return 0;

    final prevBill = MonthlyBill.fromMap(prevBillSnap.data()!, docId: prevBillId);
    if (prevBill.balancePending <= 0) return 0;

    final reqSnap = await _firestore
        .collection(AppConstants.partialRequestsCollection)
        .where('owner_id', isEqualTo: ownerId)
        .get();

    for (final doc in reqSnap.docs) {
      final req = PartialRequest.fromMap(doc.data(), docId: doc.id);
      if (req.billId == prevBillId &&
          req.approvedExtensionOption == ExtensionOption.carryForward &&
          req.status.isApproved) {
        return prevBill.balancePending;
      }
    }
    return 0;
  }
}
