import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class Inquiry {
  const Inquiry({
    required this.id,
    required this.propertyId,
    required this.propertyName,
    required this.roomId,
    required this.roomNumber,
    required this.roomCategory,
    required this.ownerId,
    this.seekerUid,
    required this.seekerName,
    required this.seekerPhone,
    this.preferredMoveInDate,
    this.message,
    this.shopName,
    this.gstNumber,
    this.status = InquiryStatus.newInquiry,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String propertyId;
  final String propertyName;
  final String roomId;
  final String roomNumber;
  final RoomCategory roomCategory;
  final String ownerId;
  final String? seekerUid;
  final String seekerName;
  final String seekerPhone;
  final DateTime? preferredMoveInDate;
  final String? message;
  final String? shopName;
  final String? gstNumber;
  final InquiryStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isShopInquiry => roomCategory == RoomCategory.shop;

  factory Inquiry.fromMap(Map<String, dynamic> map, {String? docId}) {
    return Inquiry(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      propertyName: map['property_name'] as String? ?? '',
      roomId: map['room_id'] as String? ?? '',
      roomNumber: map['room_number'] as String? ?? '',
      roomCategory: RoomCategory.fromString(map['room_category'] as String?),
      ownerId: map['owner_id'] as String? ?? '',
      seekerUid: map['seeker_uid'] as String?,
      seekerName: map['seeker_name'] as String? ?? '',
      seekerPhone: map['seeker_phone'] as String? ?? '',
      preferredMoveInDate:
          ModelParseUtils.parseNullableDate(map['preferred_move_in_date']),
      message: map['message'] as String?,
      shopName: map['shop_name'] as String?,
      gstNumber: map['gst_number'] as String?,
      status: InquiryStatus.fromString(map['status'] as String?),
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'property_name': propertyName,
      'room_id': roomId,
      'room_number': roomNumber,
      'room_category': roomCategory.value,
      'owner_id': ownerId,
      'seeker_uid': seekerUid,
      'seeker_name': seekerName,
      'seeker_phone': seekerPhone,
      'preferred_move_in_date':
          ModelParseUtils.toTimestamp(preferredMoveInDate),
      'message': message,
      'shop_name': shopName,
      'gst_number': gstNumber,
      'status': status.value,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  Inquiry copyWith({
    String? id,
    InquiryStatus? status,
    DateTime? updatedAt,
  }) {
    return Inquiry(
      id: id ?? this.id,
      propertyId: propertyId,
      propertyName: propertyName,
      roomId: roomId,
      roomNumber: roomNumber,
      roomCategory: roomCategory,
      ownerId: ownerId,
      seekerUid: seekerUid,
      seekerName: seekerName,
      seekerPhone: seekerPhone,
      preferredMoveInDate: preferredMoveInDate,
      message: message,
      shopName: shopName,
      gstNumber: gstNumber,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
