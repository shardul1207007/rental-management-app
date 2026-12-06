import 'dart:math' as math;

import '../core/constants/enums.dart';
import '../core/utils/date_utils.dart';
import 'model_parse_utils.dart';

class Tenancy {
  const Tenancy({
    required this.id,
    required this.propertyId,
    required this.roomId,
    required this.roomNumber,
    required this.roomCategory,
    required this.ownerId,
    this.tenantUid,
    required this.tenantName,
    required this.tenantPhone,
    this.isPhoneOtpVerified = false,
    this.isPreApproved = false,
    required this.nativeAddress,
    required this.emergencyContactName,
    required this.emergencyContactPhone,
    required this.agreementStartDate,
    required this.agreementExpiryDate,
    this.moveInDate,
    this.rentDueDay = 5,
    this.firstRentGraceDays = 5,
    required this.agreedMonthlyRent,
    required this.agreedSecurityDeposit,
    this.depositStatus = DepositPaymentStatus.unpaid,
    this.depositPaidAmount = 0,
    this.depositPaymentMode,
    this.depositPaymentScreenshotUrl,
    this.depositPaymentNote,
    this.depositRejectionReason,
    this.depositPaidAt,
    this.depositVerifiedAt,
    this.openingMeterReading = 0,
    this.idProofUrl,
    this.aadhaarCardUrl,
    this.panCardUrl,
    this.otherDocUrl,
    this.agreementDocUrl,
    this.moveInPhotoUrls = const [],
    this.businessName,
    this.gstNumber,
    this.shopActLicenseUrl,
    this.status = TenancyStatus.active,
    this.rulesAcceptedAt,
    this.vacateNoticeSubmittedAt,
    this.expectedVacateDate,
    this.moveOutDate,
    this.finalLightBillAmount,
    this.unpaidRentAmount,
    this.repairDeductionAmount,
    this.deductionNotes,
    this.refundableDepositAmount,
    this.settlementPdfUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String propertyId;
  final String roomId;
  final String roomNumber;
  final RoomCategory roomCategory;
  final String ownerId;
  final String? tenantUid;
  final String tenantName;
  final String tenantPhone;
  final bool isPhoneOtpVerified;
  final bool isPreApproved;
  final String nativeAddress;
  final String emergencyContactName;
  final String emergencyContactPhone;
  final DateTime agreementStartDate;
  final DateTime agreementExpiryDate;
  final DateTime? moveInDate;
  final int rentDueDay;
  final int firstRentGraceDays;
  final double agreedMonthlyRent;
  final double agreedSecurityDeposit;
  final DepositPaymentStatus depositStatus;
  final double depositPaidAmount;
  final PaymentMode? depositPaymentMode;
  final String? depositPaymentScreenshotUrl;
  final String? depositPaymentNote;
  final String? depositRejectionReason;
  final DateTime? depositPaidAt;
  final DateTime? depositVerifiedAt;
  final double openingMeterReading;
  final String? idProofUrl;
  final String? aadhaarCardUrl;
  final String? panCardUrl;
  final String? otherDocUrl;
  final String? agreementDocUrl;
  final List<String> moveInPhotoUrls;

  // Commercial Shop KYC
  final String? businessName;
  final String? gstNumber;
  final String? shopActLicenseUrl;

  // Lifecycle & Settlement
  final TenancyStatus status;
  final DateTime? rulesAcceptedAt;
  final DateTime? vacateNoticeSubmittedAt;
  final DateTime? expectedVacateDate;
  final DateTime? moveOutDate;
  final double? finalLightBillAmount;
  final double? unpaidRentAmount;
  final double? repairDeductionAmount;
  final String? deductionNotes;
  final double? refundableDepositAmount;
  final String? settlementPdfUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get needsRulesAcceptance => rulesAcceptedAt == null;
  bool get isShop => roomCategory == RoomCategory.shop;
  double get depositBalancePending =>
      math.max(0.0, agreedSecurityDeposit - depositPaidAmount);
  bool get isDepositPaid =>
      agreedSecurityDeposit <= 0 ||
      depositStatus == DepositPaymentStatus.paid ||
      depositBalancePending <= 0.01;

  bool get isDepositSubmitted =>
      depositStatus == DepositPaymentStatus.pendingApproval;

  bool get isDepositSubmittedOrPaid => isDepositPaid || isDepositSubmitted;

  bool get isWaitingForDeposit =>
      agreedSecurityDeposit > 0 && !isDepositSubmittedOrPaid;

  bool get hasMovedIn => moveInDate != null;

  /// Anchor date once the starting security deposit is paid/submitted (or
  /// move-in/agreement date if zero deposit is configured).
  DateTime? get depositPaidAnchorDate {
    if (agreedSecurityDeposit <= 0) return moveInDate ?? agreementStartDate;
    if (!isDepositSubmittedOrPaid) return null;
    return depositVerifiedAt ?? depositPaidAt ?? agreementStartDate;
  }

  /// Due deadline for the deposit-month rent (`depositPaidAnchorDate + firstRentGraceDays`).
  DateTime get firstRentDueDate {
    final anchor = AppDateUtils.dateOnly(
      depositPaidAnchorDate ?? agreementStartDate,
    );
    return AppDateUtils.cycleEndOfDayDueDate(
      anchor.add(Duration(days: firstRentGraceDays)),
    );
  }

  /// Due date for a specific billing month:
  /// - In the month the deposit was paid: `depositPaidAnchorDate + firstRentGraceDays`
  ///   (e.g. within 5 days by default, or whatever day limit the owner set).
  /// - In subsequent months: [rentDueDay] clamped to the month, never earlier than
  ///   [firstRentDueDate].
  DateTime dueDateForBillingMonth(int year, int month) {
    final anchor = AppDateUtils.dateOnly(
      depositPaidAnchorDate ?? agreementStartDate,
    );
    final graceDue = firstRentDueDate;
    if (anchor.year == year && anchor.month == month) {
      return graceDue;
    }
    final standardDue = AppDateUtils.clampedDueDateForMonth(
      year: year,
      month: month,
      dueDay: rentDueDay,
    );
    return standardDue.isBefore(graceDue) ? graceDue : standardDue;
  }

  /// First date when monthly rent unlocks (immediately on Deposit Paid day).
  DateTime get firstRentEligibleDate => AppDateUtils.dateOnly(
        depositPaidAnchorDate ?? agreementStartDate,
      );

  bool hasFirstRentUnlocked([DateTime? now]) {
    return !isWaitingForDeposit;
  }

  factory Tenancy.fromMap(Map<String, dynamic> map, {String? docId}) {
    final agreedDeposit =
        ModelParseUtils.parseDouble(map['agreed_security_deposit']);
    final paidDeposit =
        ModelParseUtils.parseDouble(map['deposit_paid_amount']);
    final rawDepositStatus = map['deposit_status'] as String?;
    final resolvedDepositStatus = rawDepositStatus != null
        ? DepositPaymentStatus.fromString(rawDepositStatus)
        : (agreedDeposit <= 0 || paidDeposit >= agreedDeposit
            ? DepositPaymentStatus.paid
            : DepositPaymentStatus.unpaid);
    final rawDepositMode = map['deposit_payment_mode'] as String?;
    return Tenancy(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      roomId: map['room_id'] as String? ?? '',
      roomNumber: map['room_number'] as String? ?? '',
      roomCategory: RoomCategory.fromString(map['room_category'] as String?),
      ownerId: map['owner_id'] as String? ?? '',
      tenantUid: map['tenant_uid'] as String?,
      tenantName: map['tenant_name'] as String? ?? '',
      tenantPhone: map['tenant_phone'] as String? ?? '',
      isPhoneOtpVerified: map['is_phone_otp_verified'] as bool? ?? false,
      isPreApproved: map['is_pre_approved'] as bool? ?? false,
      nativeAddress: map['native_address'] as String? ?? '',
      emergencyContactName: map['emergency_contact_name'] as String? ?? '',
      emergencyContactPhone: map['emergency_contact_phone'] as String? ?? '',
      agreementStartDate:
          ModelParseUtils.parseDate(map['agreement_start_date']),
      agreementExpiryDate:
          ModelParseUtils.parseDate(map['agreement_expiry_date']),
      moveInDate: ModelParseUtils.parseNullableDate(map['move_in_date']),
      rentDueDay: ModelParseUtils.parseInt(map['rent_due_day'], 5),
      firstRentGraceDays:
          ModelParseUtils.parseInt(map['first_rent_grace_days'], 5).clamp(0, 30),
      agreedMonthlyRent:
          ModelParseUtils.parseDouble(map['agreed_monthly_rent']),
      agreedSecurityDeposit: agreedDeposit,
      depositStatus: resolvedDepositStatus,
      depositPaidAmount: paidDeposit,
      depositPaymentMode:
          rawDepositMode == null ? null : PaymentMode.fromString(rawDepositMode),
      depositPaymentScreenshotUrl:
          map['deposit_payment_screenshot_url'] as String?,
      depositPaymentNote: map['deposit_payment_note'] as String?,
      depositRejectionReason: map['deposit_rejection_reason'] as String?,
      depositPaidAt: ModelParseUtils.parseNullableDate(map['deposit_paid_at']),
      depositVerifiedAt:
          ModelParseUtils.parseNullableDate(map['deposit_verified_at']),
      openingMeterReading:
          ModelParseUtils.parseDouble(map['opening_meter_reading']),
      idProofUrl: map['id_proof_url'] as String?,
      aadhaarCardUrl: map['aadhaar_card_url'] as String?,
      panCardUrl: map['pan_card_url'] as String?,
      otherDocUrl: map['other_doc_url'] as String?,
      agreementDocUrl: map['agreement_doc_url'] as String?,
      moveInPhotoUrls: ModelParseUtils.parseStringList(map['move_in_photo_urls']),
      businessName: map['business_name'] as String?,
      gstNumber: map['gst_number'] as String?,
      shopActLicenseUrl: map['shop_act_license_url'] as String?,
      status: TenancyStatus.fromString(map['status'] as String?),
      rulesAcceptedAt:
          ModelParseUtils.parseNullableDate(map['rules_accepted_at']),
      vacateNoticeSubmittedAt:
          ModelParseUtils.parseNullableDate(map['vacate_notice_submitted_at']),
      expectedVacateDate:
          ModelParseUtils.parseNullableDate(map['expected_vacate_date']),
      moveOutDate: ModelParseUtils.parseNullableDate(map['move_out_date']),
      finalLightBillAmount:
          ModelParseUtils.parseNullableDouble(map['final_light_bill_amount']),
      unpaidRentAmount:
          ModelParseUtils.parseNullableDouble(map['unpaid_rent_amount']),
      repairDeductionAmount:
          ModelParseUtils.parseNullableDouble(map['repair_deduction_amount']),
      deductionNotes: map['deduction_notes'] as String?,
      refundableDepositAmount:
          ModelParseUtils.parseNullableDouble(map['refundable_deposit_amount']),
      settlementPdfUrl: map['settlement_pdf_url'] as String?,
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
      'owner_id': ownerId,
      'tenant_uid': tenantUid,
      'tenant_name': tenantName,
      'tenant_phone': tenantPhone,
      'is_phone_otp_verified': isPhoneOtpVerified,
      'is_pre_approved': isPreApproved,
      'native_address': nativeAddress,
      'emergency_contact_name': emergencyContactName,
      'emergency_contact_phone': emergencyContactPhone,
      'agreement_start_date': ModelParseUtils.toTimestamp(agreementStartDate),
      'agreement_expiry_date': ModelParseUtils.toTimestamp(agreementExpiryDate),
      'move_in_date': ModelParseUtils.toTimestamp(moveInDate),
      'rent_due_day': rentDueDay,
      'first_rent_grace_days': firstRentGraceDays,
      'agreed_monthly_rent': agreedMonthlyRent,
      'agreed_security_deposit': agreedSecurityDeposit,
      'deposit_status': depositStatus.value,
      'deposit_paid_amount': depositPaidAmount,
      'deposit_payment_mode': depositPaymentMode?.value,
      'deposit_payment_screenshot_url': depositPaymentScreenshotUrl,
      'deposit_payment_note': depositPaymentNote,
      'deposit_rejection_reason': depositRejectionReason,
      'deposit_paid_at': ModelParseUtils.toTimestamp(depositPaidAt),
      'deposit_verified_at': ModelParseUtils.toTimestamp(depositVerifiedAt),
      'opening_meter_reading': openingMeterReading,
      'id_proof_url': idProofUrl,
      'aadhaar_card_url': aadhaarCardUrl,
      'pan_card_url': panCardUrl,
      'other_doc_url': otherDocUrl,
      'agreement_doc_url': agreementDocUrl,
      'move_in_photo_urls': moveInPhotoUrls,
      'business_name': businessName,
      'gst_number': gstNumber,
      'shop_act_license_url': shopActLicenseUrl,
      'status': status.value,
      'rules_accepted_at': ModelParseUtils.toTimestamp(rulesAcceptedAt),
      'vacate_notice_submitted_at':
          ModelParseUtils.toTimestamp(vacateNoticeSubmittedAt),
      'expected_vacate_date': ModelParseUtils.toTimestamp(expectedVacateDate),
      'move_out_date': ModelParseUtils.toTimestamp(moveOutDate),
      'final_light_bill_amount': finalLightBillAmount,
      'unpaid_rent_amount': unpaidRentAmount,
      'repair_deduction_amount': repairDeductionAmount,
      'deduction_notes': deductionNotes,
      'refundable_deposit_amount': refundableDepositAmount,
      'settlement_pdf_url': settlementPdfUrl,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  Tenancy copyWith({
    String? id,
    String? propertyId,
    String? roomId,
    String? roomNumber,
    RoomCategory? roomCategory,
    String? ownerId,
    String? tenantUid,
    String? tenantName,
    String? tenantPhone,
    bool? isPhoneOtpVerified,
    bool? isPreApproved,
    String? nativeAddress,
    String? emergencyContactName,
    String? emergencyContactPhone,
    DateTime? agreementStartDate,
    DateTime? agreementExpiryDate,
    DateTime? moveInDate,
    bool clearMoveInDate = false,
    int? rentDueDay,
    int? firstRentGraceDays,
    double? agreedMonthlyRent,
    double? agreedSecurityDeposit,
    DepositPaymentStatus? depositStatus,
    double? depositPaidAmount,
    PaymentMode? depositPaymentMode,
    String? depositPaymentScreenshotUrl,
    String? depositPaymentNote,
    String? depositRejectionReason,
    DateTime? depositPaidAt,
    DateTime? depositVerifiedAt,
    double? openingMeterReading,
    String? idProofUrl,
    String? aadhaarCardUrl,
    String? panCardUrl,
    String? otherDocUrl,
    String? agreementDocUrl,
    List<String>? moveInPhotoUrls,
    String? businessName,
    String? gstNumber,
    String? shopActLicenseUrl,
    TenancyStatus? status,
    DateTime? rulesAcceptedAt,
    DateTime? vacateNoticeSubmittedAt,
    DateTime? expectedVacateDate,
    DateTime? moveOutDate,
    double? finalLightBillAmount,
    double? unpaidRentAmount,
    double? repairDeductionAmount,
    String? deductionNotes,
    double? refundableDepositAmount,
    String? settlementPdfUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Tenancy(
      id: id ?? this.id,
      propertyId: propertyId ?? this.propertyId,
      roomId: roomId ?? this.roomId,
      roomNumber: roomNumber ?? this.roomNumber,
      roomCategory: roomCategory ?? this.roomCategory,
      ownerId: ownerId ?? this.ownerId,
      tenantUid: tenantUid ?? this.tenantUid,
      tenantName: tenantName ?? this.tenantName,
      tenantPhone: tenantPhone ?? this.tenantPhone,
      isPhoneOtpVerified: isPhoneOtpVerified ?? this.isPhoneOtpVerified,
      isPreApproved: isPreApproved ?? this.isPreApproved,
      nativeAddress: nativeAddress ?? this.nativeAddress,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      agreementStartDate: agreementStartDate ?? this.agreementStartDate,
      agreementExpiryDate: agreementExpiryDate ?? this.agreementExpiryDate,
      moveInDate: clearMoveInDate ? null : (moveInDate ?? this.moveInDate),
      rentDueDay: rentDueDay ?? this.rentDueDay,
      firstRentGraceDays: firstRentGraceDays ?? this.firstRentGraceDays,
      agreedMonthlyRent: agreedMonthlyRent ?? this.agreedMonthlyRent,
      agreedSecurityDeposit:
          agreedSecurityDeposit ?? this.agreedSecurityDeposit,
      depositStatus: depositStatus ?? this.depositStatus,
      depositPaidAmount: depositPaidAmount ?? this.depositPaidAmount,
      depositPaymentMode: depositPaymentMode ?? this.depositPaymentMode,
      depositPaymentScreenshotUrl:
          depositPaymentScreenshotUrl ?? this.depositPaymentScreenshotUrl,
      depositPaymentNote: depositPaymentNote ?? this.depositPaymentNote,
      depositRejectionReason:
          depositRejectionReason ?? this.depositRejectionReason,
      depositPaidAt: depositPaidAt ?? this.depositPaidAt,
      depositVerifiedAt: depositVerifiedAt ?? this.depositVerifiedAt,
      openingMeterReading: openingMeterReading ?? this.openingMeterReading,
      idProofUrl: idProofUrl ?? this.idProofUrl,
      aadhaarCardUrl: aadhaarCardUrl ?? this.aadhaarCardUrl,
      panCardUrl: panCardUrl ?? this.panCardUrl,
      otherDocUrl: otherDocUrl ?? this.otherDocUrl,
      agreementDocUrl: agreementDocUrl ?? this.agreementDocUrl,
      moveInPhotoUrls: moveInPhotoUrls ?? this.moveInPhotoUrls,
      businessName: businessName ?? this.businessName,
      gstNumber: gstNumber ?? this.gstNumber,
      shopActLicenseUrl: shopActLicenseUrl ?? this.shopActLicenseUrl,
      status: status ?? this.status,
      rulesAcceptedAt: rulesAcceptedAt ?? this.rulesAcceptedAt,
      vacateNoticeSubmittedAt:
          vacateNoticeSubmittedAt ?? this.vacateNoticeSubmittedAt,
      expectedVacateDate: expectedVacateDate ?? this.expectedVacateDate,
      moveOutDate: moveOutDate ?? this.moveOutDate,
      finalLightBillAmount: finalLightBillAmount ?? this.finalLightBillAmount,
      unpaidRentAmount: unpaidRentAmount ?? this.unpaidRentAmount,
      repairDeductionAmount:
          repairDeductionAmount ?? this.repairDeductionAmount,
      deductionNotes: deductionNotes ?? this.deductionNotes,
      refundableDepositAmount:
          refundableDepositAmount ?? this.refundableDepositAmount,
      settlementPdfUrl: settlementPdfUrl ?? this.settlementPdfUrl,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
