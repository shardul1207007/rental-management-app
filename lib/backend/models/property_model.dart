import '../constants/enums.dart';
import 'model_parse_utils.dart';

class Property {
  const Property({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.ownerPhone,
    required this.name,
    required this.city,
    required this.locality,
    required this.fullAddress,
    this.latitude,
    this.longitude,
    required this.residentialElectricityRate,
    required this.commercialElectricityRate,
    this.defaultRentGraceDaysAfterDeposit = 5,
    this.rentReminderDaysBeforeDue = 5,
    this.isPublicListed = true,
    this.showOwnerPhonePublicly = false,
    this.activeBroadcastTitle,
    this.activeBroadcastMessage,
    this.activeBroadcastAt,
    this.activeCategories = const [],
    this.photoUrls = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String ownerName;
  final String ownerPhone;
  final String name;
  final String city;
  final String locality;
  final String fullAddress;
  final double? latitude;
  final double? longitude;
  final double residentialElectricityRate;
  final double commercialElectricityRate;
  final int defaultRentGraceDaysAfterDeposit;
  final int rentReminderDaysBeforeDue;
  final bool isPublicListed;
  final bool showOwnerPhonePublicly;
  final String? activeBroadcastTitle;
  final String? activeBroadcastMessage;
  final DateTime? activeBroadcastAt;
  final List<RoomCategory> activeCategories;
  final List<String> photoUrls;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get hasActiveBroadcast =>
      activeBroadcastMessage != null && activeBroadcastMessage!.trim().isNotEmpty;

  double rateForCategory(RoomCategory category) {
    return category.isCommercial
        ? commercialElectricityRate
        : residentialElectricityRate;
  }

  factory Property.fromMap(Map<String, dynamic> map, {String? docId}) {
    final categoryStrings =
        ModelParseUtils.parseStringList(map['active_categories']);
    return Property(
      id: docId ?? (map['id'] as String? ?? ''),
      ownerId: map['owner_id'] as String? ?? '',
      ownerName: map['owner_name'] as String? ?? '',
      ownerPhone: map['owner_phone'] as String? ?? '',
      name: map['name'] as String? ?? '',
      city: map['city'] as String? ?? '',
      locality: map['locality'] as String? ?? '',
      fullAddress: map['full_address'] as String? ?? '',
      latitude: ModelParseUtils.parseNullableDouble(map['latitude']),
      longitude: ModelParseUtils.parseNullableDouble(map['longitude']),
      residentialElectricityRate:
          ModelParseUtils.parseDouble(map['residential_electricity_rate'], 9.0),
      commercialElectricityRate:
          ModelParseUtils.parseDouble(map['commercial_electricity_rate'], 12.0),
      defaultRentGraceDaysAfterDeposit: ModelParseUtils.parseInt(
        map['default_rent_grace_days_after_deposit'],
        5,
      ).clamp(0, 30),
      rentReminderDaysBeforeDue: ModelParseUtils.parseInt(
        map['rent_reminder_days_before_due'],
        5,
      ).clamp(0, 30),
      isPublicListed: map['is_public_listed'] as bool? ?? true,
      showOwnerPhonePublicly: map['show_owner_phone_publicly'] as bool? ?? false,
      activeBroadcastTitle: map['active_broadcast_title'] as String?,
      activeBroadcastMessage: map['active_broadcast_message'] as String?,
      activeBroadcastAt:
          ModelParseUtils.parseNullableDate(map['active_broadcast_at']),
      activeCategories:
          categoryStrings.map(RoomCategory.fromString).toList(),
      photoUrls: ModelParseUtils.parseStringList(map['photo_urls']),
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'owner_id': ownerId,
      'owner_name': ownerName,
      'owner_phone': ownerPhone,
      'name': name,
      'city': city,
      'locality': locality,
      'full_address': fullAddress,
      'latitude': latitude,
      'longitude': longitude,
      'residential_electricity_rate': residentialElectricityRate,
      'commercial_electricity_rate': commercialElectricityRate,
      'default_rent_grace_days_after_deposit': defaultRentGraceDaysAfterDeposit,
      'rent_reminder_days_before_due': rentReminderDaysBeforeDue,
      'is_public_listed': isPublicListed,
      'show_owner_phone_publicly': showOwnerPhonePublicly,
      'active_broadcast_title': activeBroadcastTitle,
      'active_broadcast_message': activeBroadcastMessage,
      'active_broadcast_at': ModelParseUtils.toTimestamp(activeBroadcastAt),
      'active_categories': activeCategories.map((e) => e.value).toList(),
      'photo_urls': photoUrls,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  Property copyWith({
    String? id,
    String? ownerId,
    String? ownerName,
    String? ownerPhone,
    String? name,
    String? city,
    String? locality,
    String? fullAddress,
    double? latitude,
    double? longitude,
    double? residentialElectricityRate,
    double? commercialElectricityRate,
    int? defaultRentGraceDaysAfterDeposit,
    int? rentReminderDaysBeforeDue,
    bool? isPublicListed,
    bool? showOwnerPhonePublicly,
    String? activeBroadcastTitle,
    String? activeBroadcastMessage,
    DateTime? activeBroadcastAt,
    bool clearBroadcast = false,
    List<RoomCategory>? activeCategories,
    List<String>? photoUrls,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Property(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      ownerName: ownerName ?? this.ownerName,
      ownerPhone: ownerPhone ?? this.ownerPhone,
      name: name ?? this.name,
      city: city ?? this.city,
      locality: locality ?? this.locality,
      fullAddress: fullAddress ?? this.fullAddress,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      residentialElectricityRate:
          residentialElectricityRate ?? this.residentialElectricityRate,
      commercialElectricityRate:
          commercialElectricityRate ?? this.commercialElectricityRate,
      defaultRentGraceDaysAfterDeposit: defaultRentGraceDaysAfterDeposit ??
          this.defaultRentGraceDaysAfterDeposit,
      rentReminderDaysBeforeDue:
          rentReminderDaysBeforeDue ?? this.rentReminderDaysBeforeDue,
      isPublicListed: isPublicListed ?? this.isPublicListed,
      showOwnerPhonePublicly:
          showOwnerPhonePublicly ?? this.showOwnerPhonePublicly,
      activeBroadcastTitle: clearBroadcast
          ? null
          : (activeBroadcastTitle ?? this.activeBroadcastTitle),
      activeBroadcastMessage: clearBroadcast
          ? null
          : (activeBroadcastMessage ?? this.activeBroadcastMessage),
      activeBroadcastAt: clearBroadcast
          ? null
          : (activeBroadcastAt ?? this.activeBroadcastAt),
      activeCategories: activeCategories ?? this.activeCategories,
      photoUrls: photoUrls ?? this.photoUrls,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
