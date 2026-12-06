import '../core/constants/app_constants.dart';
import '../core/constants/enums.dart';
import '../core/utils/date_utils.dart';
import 'model_parse_utils.dart';

class MonthlyBill {
  const MonthlyBill({
    required this.id,
    required this.propertyId,
    required this.roomId,
    required this.roomNumber,
    required this.roomCategory,
    required this.tenancyId,
    required this.ownerId,
    this.tenantUid,
    required this.tenantName,
    required this.tenantPhone,
    required this.billingMonth,
    required this.baseRent,
    this.carryForwardAmount = 0,
    this.meterPrevReading = 0,
    this.meterCurrReading = 0,
    this.unitsConsumed = 0,
    required this.electricityRatePerUnit,
    this.lightBillAmount = 0,
    this.isFlatLightBill = false,
    this.meterPhotoUrl,
    this.lightBillStatus = LightBillStatus.awaitingReading,
    required this.totalPayable,
    this.amountPaid = 0,
    required this.balancePending,
    required this.dueDate,
    this.extendedDueDate,
    this.status = BillStatus.awaitingReading,
    this.paymentMode,
    this.paymentScreenshotUrl,
    this.paymentNote,
    this.rejectionReason,
    this.paidAt,
    this.verifiedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String propertyId;
  final String roomId;
  final String roomNumber;
  final RoomCategory roomCategory;
  final String tenancyId;
  final String ownerId;
  final String? tenantUid;
  final String tenantName;
  final String tenantPhone;
  final String billingMonth;
  final double baseRent;
  final double carryForwardAmount;
  final double meterPrevReading;
  final double meterCurrReading;
  final double unitsConsumed;
  final double electricityRatePerUnit;
  final double lightBillAmount;
  final bool isFlatLightBill;
  final String? meterPhotoUrl;
  final LightBillStatus lightBillStatus;
  final double totalPayable;
  final double amountPaid;
  final double balancePending;
  final DateTime dueDate;
  final DateTime? extendedDueDate;
  final BillStatus status;
  final PaymentMode? paymentMode;
  final String? paymentScreenshotUrl;
  final String? paymentNote;
  final String? rejectionReason;
  final DateTime? paidAt;
  final DateTime? verifiedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  DateTime get effectiveDueDate => extendedDueDate ?? dueDate;

  bool get isPaid => status == BillStatus.paid || balancePending <= 0.01;

  bool isOverdue([DateTime? now]) {
    if (isPaid || status == BillStatus.pendingApproval) {
      return false;
    }
    return overdueDays(now) > 0;
  }

  int overdueDays([DateTime? now]) {
    if (isPaid || status == BillStatus.pendingApproval) {
      return 0;
    }
    return AppDateUtils.daysOverdue(effectiveDueDate, now);
  }

  int daysUntilDue([DateTime? now]) {
    if (isPaid) return 0;
    return AppDateUtils.daysUntilDue(effectiveDueDate, now);
  }

  bool canRequestPartialExtension([DateTime? now]) {
    if (isPaid) return false;
    final daysUntil = AppDateUtils.daysUntilDue(dueDate, now);
    return daysUntil >= AppConstants.minDaysBeforeDueForPartialRequest;
  }

  factory MonthlyBill.fromMap(Map<String, dynamic> map, {String? docId}) {
    final paymentModeRaw = map['payment_mode'] as String?;
    return MonthlyBill(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      roomId: map['room_id'] as String? ?? '',
      roomNumber: map['room_number'] as String? ?? '',
      roomCategory: RoomCategory.fromString(map['room_category'] as String?),
      tenancyId: map['tenancy_id'] as String? ?? '',
      ownerId: map['owner_id'] as String? ?? '',
      tenantUid: map['tenant_uid'] as String?,
      tenantName: map['tenant_name'] as String? ?? '',
      tenantPhone: map['tenant_phone'] as String? ?? '',
      billingMonth: map['billing_month'] as String? ?? '',
      baseRent: ModelParseUtils.parseDouble(map['base_rent']),
      carryForwardAmount:
          ModelParseUtils.parseDouble(map['carry_forward_amount']),
      meterPrevReading:
          ModelParseUtils.parseDouble(map['meter_prev_reading']),
      meterCurrReading:
          ModelParseUtils.parseDouble(map['meter_curr_reading']),
      unitsConsumed: ModelParseUtils.parseDouble(map['units_consumed']),
      electricityRatePerUnit:
          ModelParseUtils.parseDouble(map['electricity_rate_per_unit'], 9.0),
      lightBillAmount: ModelParseUtils.parseDouble(map['light_bill_amount']),
      isFlatLightBill: map['is_flat_light_bill'] as bool? ?? false,
      meterPhotoUrl: map['meter_photo_url'] as String?,
      lightBillStatus:
          LightBillStatus.fromString(map['light_bill_status'] as String?),
      totalPayable: ModelParseUtils.parseDouble(map['total_payable']),
      amountPaid: ModelParseUtils.parseDouble(map['amount_paid']),
      balancePending: ModelParseUtils.parseDouble(map['balance_pending']),
      dueDate: ModelParseUtils.parseDate(map['due_date']),
      extendedDueDate:
          ModelParseUtils.parseNullableDate(map['extended_due_date']),
      status: BillStatus.fromString(map['status'] as String?),
      paymentMode:
          paymentModeRaw == null ? null : PaymentMode.fromString(paymentModeRaw),
      paymentScreenshotUrl: map['payment_screenshot_url'] as String?,
      paymentNote: map['payment_note'] as String?,
      rejectionReason: map['rejection_reason'] as String?,
      paidAt: ModelParseUtils.parseNullableDate(map['paid_at']),
      verifiedAt: ModelParseUtils.parseNullableDate(map['verified_at']),
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'room_id': roomId,
      'room_number': roomNumber,
      'room_category': roomCategory.value,
      'tenancy_id': tenancyId,
      'owner_id': ownerId,
      'tenant_uid': tenantUid,
      'tenant_name': tenantName,
      'tenant_phone': tenantPhone,
      'billing_month': billingMonth,
      'base_rent': baseRent,
      'carry_forward_amount': carryForwardAmount,
      'meter_prev_reading': meterPrevReading,
      'meter_curr_reading': meterCurrReading,
      'units_consumed': unitsConsumed,
      'electricity_rate_per_unit': electricityRatePerUnit,
      'light_bill_amount': lightBillAmount,
      'is_flat_light_bill': isFlatLightBill,
      'meter_photo_url': meterPhotoUrl,
      'light_bill_status': lightBillStatus.value,
      'total_payable': totalPayable,
      'amount_paid': amountPaid,
      'balance_pending': balancePending,
      'due_date': ModelParseUtils.toTimestamp(dueDate),
      'extended_due_date': ModelParseUtils.toTimestamp(extendedDueDate),
      'status': status.value,
      'payment_mode': paymentMode?.value,
      'payment_screenshot_url': paymentScreenshotUrl,
      'payment_note': paymentNote,
      'rejection_reason': rejectionReason,
      'paid_at': ModelParseUtils.toTimestamp(paidAt),
      'verified_at': ModelParseUtils.toTimestamp(verifiedAt),
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  MonthlyBill copyWith({
    String? id,
    String? propertyId,
    String? roomId,
    String? roomNumber,
    RoomCategory? roomCategory,
    String? tenancyId,
    String? ownerId,
    String? tenantUid,
    String? tenantName,
    String? tenantPhone,
    String? billingMonth,
    double? baseRent,
    double? carryForwardAmount,
    double? meterPrevReading,
    double? meterCurrReading,
    double? unitsConsumed,
    double? electricityRatePerUnit,
    double? lightBillAmount,
    bool? isFlatLightBill,
    String? meterPhotoUrl,
    LightBillStatus? lightBillStatus,
    double? totalPayable,
    double? amountPaid,
    double? balancePending,
    DateTime? dueDate,
    DateTime? extendedDueDate,
    BillStatus? status,
    PaymentMode? paymentMode,
    String? paymentScreenshotUrl,
    String? paymentNote,
    String? rejectionReason,
    DateTime? paidAt,
    DateTime? verifiedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MonthlyBill(
      id: id ?? this.id,
      propertyId: propertyId ?? this.propertyId,
      roomId: roomId ?? this.roomId,
      roomNumber: roomNumber ?? this.roomNumber,
      roomCategory: roomCategory ?? this.roomCategory,
      tenancyId: tenancyId ?? this.tenancyId,
      ownerId: ownerId ?? this.ownerId,
      tenantUid: tenantUid ?? this.tenantUid,
      tenantName: tenantName ?? this.tenantName,
      tenantPhone: tenantPhone ?? this.tenantPhone,
      billingMonth: billingMonth ?? this.billingMonth,
      baseRent: baseRent ?? this.baseRent,
      carryForwardAmount: carryForwardAmount ?? this.carryForwardAmount,
      meterPrevReading: meterPrevReading ?? this.meterPrevReading,
      meterCurrReading: meterCurrReading ?? this.meterCurrReading,
      unitsConsumed: unitsConsumed ?? this.unitsConsumed,
      electricityRatePerUnit:
          electricityRatePerUnit ?? this.electricityRatePerUnit,
      lightBillAmount: lightBillAmount ?? this.lightBillAmount,
      isFlatLightBill: isFlatLightBill ?? this.isFlatLightBill,
      meterPhotoUrl: meterPhotoUrl ?? this.meterPhotoUrl,
      lightBillStatus: lightBillStatus ?? this.lightBillStatus,
      totalPayable: totalPayable ?? this.totalPayable,
      amountPaid: amountPaid ?? this.amountPaid,
      balancePending: balancePending ?? this.balancePending,
      dueDate: dueDate ?? this.dueDate,
      extendedDueDate: extendedDueDate ?? this.extendedDueDate,
      status: status ?? this.status,
      paymentMode: paymentMode ?? this.paymentMode,
      paymentScreenshotUrl: paymentScreenshotUrl ?? this.paymentScreenshotUrl,
      paymentNote: paymentNote ?? this.paymentNote,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      paidAt: paidAt ?? this.paidAt,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
