import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class IssueNotice {
  const IssueNotice({
    required this.id,
    required this.propertyId,
    this.roomId,
    this.roomNumber,
    this.tenancyId,
    required this.ownerId,
    this.tenantUid,
    this.tenantName,
    required this.type,
    this.issueCategory,
    required this.title,
    required this.description,
    this.photoUrl,
    this.status = IssueStatus.open,
    this.ownerResponse,
    required this.billingMonth,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
  });

  final String id;
  final String propertyId;
  final String? roomId;
  final String? roomNumber;
  final String? tenancyId;
  final String ownerId;
  final String? tenantUid;
  final String? tenantName;
  final IssueNoticeType type;
  final IssueCategory? issueCategory;
  final String title;
  final String description;
  final String? photoUrl;
  final IssueStatus status;
  final String? ownerResponse;
  final String billingMonth;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;

  factory IssueNotice.fromMap(Map<String, dynamic> map, {String? docId}) {
    final categoryRaw = map['issue_category'] as String?;
    return IssueNotice(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      roomId: map['room_id'] as String?,
      roomNumber: map['room_number'] as String?,
      tenancyId: map['tenancy_id'] as String?,
      ownerId: map['owner_id'] as String? ?? '',
      tenantUid: map['tenant_uid'] as String?,
      tenantName: map['tenant_name'] as String?,
      type: IssueNoticeType.fromString(map['type'] as String?),
      issueCategory:
          categoryRaw == null ? null : IssueCategory.fromString(categoryRaw),
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      photoUrl: map['photo_url'] as String?,
      status: IssueStatus.fromString(map['status'] as String?),
      ownerResponse: map['owner_response'] as String?,
      billingMonth: map['billing_month'] as String? ?? '',
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
      resolvedAt: ModelParseUtils.parseNullableDate(map['resolved_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'room_id': roomId,
      'room_number': roomNumber,
      'tenancy_id': tenancyId,
      'owner_id': ownerId,
      'tenant_uid': tenantUid,
      'tenant_name': tenantName,
      'type': type.value,
      'issue_category': issueCategory?.value,
      'title': title,
      'description': description,
      'photo_url': photoUrl,
      'status': status.value,
      'owner_response': ownerResponse,
      'billing_month': billingMonth,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
      'resolved_at': ModelParseUtils.toTimestamp(resolvedAt),
    };
  }

  IssueNotice copyWith({
    String? id,
    IssueStatus? status,
    String? ownerResponse,
    DateTime? updatedAt,
    DateTime? resolvedAt,
  }) {
    return IssueNotice(
      id: id ?? this.id,
      propertyId: propertyId,
      roomId: roomId,
      roomNumber: roomNumber,
      tenancyId: tenancyId,
      ownerId: ownerId,
      tenantUid: tenantUid,
      tenantName: tenantName,
      type: type,
      issueCategory: issueCategory,
      title: title,
      description: description,
      photoUrl: photoUrl,
      status: status ?? this.status,
      ownerResponse: ownerResponse ?? this.ownerResponse,
      billingMonth: billingMonth,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
