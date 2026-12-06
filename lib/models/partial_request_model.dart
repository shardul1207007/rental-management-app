import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class PartialRequest {
  const PartialRequest({
    required this.id,
    required this.propertyId,
    required this.roomId,
    required this.roomNumber,
    required this.tenancyId,
    required this.billId,
    required this.billingMonth,
    required this.ownerId,
    this.tenantUid,
    required this.tenantName,
    required this.proposedPartialAmount,
    required this.remainingBalance,
    required this.requestedExtensionOption,
    this.approvedExtensionOption,
    required this.reason,
    this.status = PartialRequestStatus.pending,
    required this.originalDueDate,
    this.approvedExtendedDueDate,
    this.ownerRemark,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String propertyId;
  final String roomId;
  final String roomNumber;
  final String tenancyId;
  final String billId;
  final String billingMonth;
  final String ownerId;
  final String? tenantUid;
  final String tenantName;
  final double proposedPartialAmount;
  final double remainingBalance;
  final ExtensionOption requestedExtensionOption;
  final ExtensionOption? approvedExtensionOption;
  final String reason;
  final PartialRequestStatus status;
  final DateTime originalDueDate;
  final DateTime? approvedExtendedDueDate;
  final String? ownerRemark;
  final DateTime createdAt;
  final DateTime? respondedAt;

  factory PartialRequest.fromMap(Map<String, dynamic> map, {String? docId}) {
    final approvedOptRaw = map['approved_extension_option'] as String?;
    return PartialRequest(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      roomId: map['room_id'] as String? ?? '',
      roomNumber: map['room_number'] as String? ?? '',
      tenancyId: map['tenancy_id'] as String? ?? '',
      billId: map['bill_id'] as String? ?? '',
      billingMonth: map['billing_month'] as String? ?? '',
      ownerId: map['owner_id'] as String? ?? '',
      tenantUid: map['tenant_uid'] as String?,
      tenantName: map['tenant_name'] as String? ?? '',
      proposedPartialAmount:
          ModelParseUtils.parseDouble(map['proposed_partial_amount']),
      remainingBalance: ModelParseUtils.parseDouble(map['remaining_balance']),
      requestedExtensionOption: ExtensionOption.fromString(
          map['requested_extension_option'] as String?),
      approvedExtensionOption: approvedOptRaw == null
          ? null
          : ExtensionOption.fromString(approvedOptRaw),
      reason: map['reason'] as String? ?? '',
      status: PartialRequestStatus.fromString(map['status'] as String?),
      originalDueDate: ModelParseUtils.parseDate(map['original_due_date']),
      approvedExtendedDueDate:
          ModelParseUtils.parseNullableDate(map['approved_extended_due_date']),
      ownerRemark: map['owner_remark'] as String?,
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      respondedAt: ModelParseUtils.parseNullableDate(map['responded_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'room_id': roomId,
      'room_number': roomNumber,
      'tenancy_id': tenancyId,
      'bill_id': billId,
      'billing_month': billingMonth,
      'owner_id': ownerId,
      'tenant_uid': tenantUid,
      'tenant_name': tenantName,
      'proposed_partial_amount': proposedPartialAmount,
      'remaining_balance': remainingBalance,
      'requested_extension_option': requestedExtensionOption.value,
      'approved_extension_option': approvedExtensionOption?.value,
      'reason': reason,
      'status': status.value,
      'original_due_date': ModelParseUtils.toTimestamp(originalDueDate),
      'approved_extended_due_date':
          ModelParseUtils.toTimestamp(approvedExtendedDueDate),
      'owner_remark': ownerRemark,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'responded_at': ModelParseUtils.toTimestamp(respondedAt),
    };
  }

  PartialRequest copyWith({
    String? id,
    ExtensionOption? approvedExtensionOption,
    PartialRequestStatus? status,
    DateTime? approvedExtendedDueDate,
    String? ownerRemark,
    DateTime? respondedAt,
  }) {
    return PartialRequest(
      id: id ?? this.id,
      propertyId: propertyId,
      roomId: roomId,
      roomNumber: roomNumber,
      tenancyId: tenancyId,
      billId: billId,
      billingMonth: billingMonth,
      ownerId: ownerId,
      tenantUid: tenantUid,
      tenantName: tenantName,
      proposedPartialAmount: proposedPartialAmount,
      remainingBalance: remainingBalance,
      requestedExtensionOption: requestedExtensionOption,
      approvedExtensionOption:
          approvedExtensionOption ?? this.approvedExtensionOption,
      reason: reason,
      status: status ?? this.status,
      originalDueDate: originalDueDate,
      approvedExtendedDueDate:
          approvedExtendedDueDate ?? this.approvedExtendedDueDate,
      ownerRemark: ownerRemark ?? this.ownerRemark,
      createdAt: createdAt,
      respondedAt: respondedAt ?? this.respondedAt,
    );
  }
}
