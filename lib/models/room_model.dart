import '../core/constants/enums.dart';
import '../core/utils/date_utils.dart';
import 'model_parse_utils.dart';

class Room {
  const Room({
    required this.id,
    required this.propertyId,
    required this.ownerId,
    required this.roomNumber,
    required this.category,
    required this.monthlyRent,
    required this.securityDeposit,
    this.status = RoomStatus.vacant,
    this.carpetAreaSqFt,
    this.ratePerSqFt,
    this.shopFrontage,
    this.currentTenancyId,
    this.currentTenantUid,
    this.currentTenantName,
    this.currentTenantPhone,
    this.agreementExpiryDate,
    this.expectedVacateDate,
    this.lastMeterReading = 0,
    this.photoUrls = const [],
    this.propertyName = '',
    this.city = '',
    this.locality = '',
    this.isPublicListed = true,
    this.showOwnerPhonePublicly = false,
    this.ownerPhone = '',
    required this.updatedAt,
  });

  final String id;
  final String propertyId;
  final String ownerId;
  final String roomNumber;
  final RoomCategory category;
  final double monthlyRent;
  final double securityDeposit;
  final RoomStatus status;

  // Commercial Shop specific fields
  final double? carpetAreaSqFt;
  final double? ratePerSqFt;
  final ShopFrontage? shopFrontage;

  // Active occupancy metadata
  final String? currentTenancyId;
  final String? currentTenantUid;
  final String? currentTenantName;
  final String? currentTenantPhone;
  final DateTime? agreementExpiryDate;
  final DateTime? expectedVacateDate;
  final double lastMeterReading;
  final List<String> photoUrls;

  // Denormalized fields for fast public discovery queries
  final String propertyName;
  final String city;
  final String locality;
  final bool isPublicListed;
  final bool showOwnerPhonePublicly;
  final String ownerPhone;
  final DateTime updatedAt;

  bool get isVacant => status == RoomStatus.vacant;
  bool get isShop => category == RoomCategory.shop;
  bool get isAgreementExpiringSoon =>
      !isVacant && AppDateUtils.isAgreementExpiringSoon(agreementExpiryDate);

  factory Room.fromMap(Map<String, dynamic> map, {String? docId}) {
    final frontageRaw = map['shop_frontage'] as String?;
    return Room(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      ownerId: map['owner_id'] as String? ?? '',
      roomNumber: map['room_number'] as String? ?? '',
      category: RoomCategory.fromString(map['category'] as String?),
      monthlyRent: ModelParseUtils.parseDouble(map['monthly_rent']),
      securityDeposit: ModelParseUtils.parseDouble(map['security_deposit']),
      status: RoomStatus.fromString(map['status'] as String?),
      carpetAreaSqFt:
          ModelParseUtils.parseNullableDouble(map['carpet_area_sq_ft']),
      ratePerSqFt: ModelParseUtils.parseNullableDouble(map['rate_per_sq_ft']),
      shopFrontage:
          frontageRaw == null ? null : ShopFrontage.fromString(frontageRaw),
      currentTenancyId: map['current_tenancy_id'] as String?,
      currentTenantUid: map['current_tenant_uid'] as String?,
      currentTenantName: map['current_tenant_name'] as String?,
      currentTenantPhone: map['current_tenant_phone'] as String?,
      agreementExpiryDate:
          ModelParseUtils.parseNullableDate(map['agreement_expiry_date']),
      expectedVacateDate:
          ModelParseUtils.parseNullableDate(map['expected_vacate_date']),
      lastMeterReading:
          ModelParseUtils.parseDouble(map['last_meter_reading']),
      photoUrls: ModelParseUtils.parseStringList(map['photo_urls']),
      propertyName: map['property_name'] as String? ?? '',
      city: map['city'] as String? ?? '',
      locality: map['locality'] as String? ?? '',
      isPublicListed: map['is_public_listed'] as bool? ?? true,
      showOwnerPhonePublicly:
          map['show_owner_phone_publicly'] as bool? ?? false,
      ownerPhone: map['owner_phone'] as String? ?? '',
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'owner_id': ownerId,
      'room_number': roomNumber,
      'category': category.value,
      'monthly_rent': monthlyRent,
      'security_deposit': securityDeposit,
      'status': status.value,
      'carpet_area_sq_ft': carpetAreaSqFt,
      'rate_per_sq_ft': ratePerSqFt,
      'shop_frontage': shopFrontage?.value,
      'current_tenancy_id': currentTenancyId,
      'current_tenant_uid': currentTenantUid,
      'current_tenant_name': currentTenantName,
      'current_tenant_phone': currentTenantPhone,
      'agreement_expiry_date': ModelParseUtils.toTimestamp(agreementExpiryDate),
      'expected_vacate_date': ModelParseUtils.toTimestamp(expectedVacateDate),
      'last_meter_reading': lastMeterReading,
      'photo_urls': photoUrls,
      'property_name': propertyName,
      'city': city,
      'locality': locality,
      'is_public_listed': isPublicListed,
      'show_owner_phone_publicly': showOwnerPhonePublicly,
      'owner_phone': ownerPhone,
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  Room copyWith({
    String? id,
    String? propertyId,
    String? ownerId,
    String? roomNumber,
    RoomCategory? category,
    double? monthlyRent,
    double? securityDeposit,
    RoomStatus? status,
    double? carpetAreaSqFt,
    double? ratePerSqFt,
    ShopFrontage? shopFrontage,
    String? currentTenancyId,
    String? currentTenantUid,
    String? currentTenantName,
    String? currentTenantPhone,
    DateTime? agreementExpiryDate,
    DateTime? expectedVacateDate,
    bool clearOccupancy = false,
    double? lastMeterReading,
    List<String>? photoUrls,
    String? propertyName,
    String? city,
    String? locality,
    bool? isPublicListed,
    bool? showOwnerPhonePublicly,
    String? ownerPhone,
    DateTime? updatedAt,
  }) {
    return Room(
      id: id ?? this.id,
      propertyId: propertyId ?? this.propertyId,
      ownerId: ownerId ?? this.ownerId,
      roomNumber: roomNumber ?? this.roomNumber,
      category: category ?? this.category,
      monthlyRent: monthlyRent ?? this.monthlyRent,
      securityDeposit: securityDeposit ?? this.securityDeposit,
      status: status ?? this.status,
      carpetAreaSqFt: carpetAreaSqFt ?? this.carpetAreaSqFt,
      ratePerSqFt: ratePerSqFt ?? this.ratePerSqFt,
      shopFrontage: shopFrontage ?? this.shopFrontage,
      currentTenancyId:
          clearOccupancy ? null : (currentTenancyId ?? this.currentTenancyId),
      currentTenantUid:
          clearOccupancy ? null : (currentTenantUid ?? this.currentTenantUid),
      currentTenantName:
          clearOccupancy ? null : (currentTenantName ?? this.currentTenantName),
      currentTenantPhone: clearOccupancy
          ? null
          : (currentTenantPhone ?? this.currentTenantPhone),
      agreementExpiryDate: clearOccupancy
          ? null
          : (agreementExpiryDate ?? this.agreementExpiryDate),
      expectedVacateDate: clearOccupancy
          ? null
          : (expectedVacateDate ?? this.expectedVacateDate),
      lastMeterReading: lastMeterReading ?? this.lastMeterReading,
      photoUrls: photoUrls ?? this.photoUrls,
      propertyName: propertyName ?? this.propertyName,
      city: city ?? this.city,
      locality: locality ?? this.locality,
      isPublicListed: isPublicListed ?? this.isPublicListed,
      showOwnerPhonePublicly:
          showOwnerPhonePublicly ?? this.showOwnerPhonePublicly,
      ownerPhone: ownerPhone ?? this.ownerPhone,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
