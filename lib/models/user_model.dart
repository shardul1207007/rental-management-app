import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class User {
  const User({
    required this.id,
    required this.phoneNumber,
    this.fullName,
    required this.role,
    this.preferredLanguage = 'en',
    this.fcmTokens = const [],
    this.activePropertyId,
    this.activeTenancyId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String phoneNumber;
  final String? fullName;
  final UserRole role;
  final String preferredLanguage;
  final List<String> fcmTokens;
  final String? activePropertyId;
  final String? activeTenancyId;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory User.fromMap(Map<String, dynamic> map, {String? docId}) {
    return User(
      id: docId ?? (map['id'] as String? ?? ''),
      phoneNumber: map['phone_number'] as String? ?? '',
      fullName: map['full_name'] as String?,
      role: UserRole.fromString(map['role'] as String?),
      preferredLanguage: map['preferred_language'] as String? ?? 'en',
      fcmTokens: ModelParseUtils.parseStringList(map['fcm_tokens']),
      activePropertyId: map['active_property_id'] as String?,
      activeTenancyId: map['active_tenancy_id'] as String?,
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'phone_number': phoneNumber,
      'full_name': fullName,
      'role': role.value,
      'preferred_language': preferredLanguage,
      'fcm_tokens': fcmTokens,
      'active_property_id': activePropertyId,
      'active_tenancy_id': activeTenancyId,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  User copyWith({
    String? id,
    String? phoneNumber,
    String? fullName,
    UserRole? role,
    String? preferredLanguage,
    List<String>? fcmTokens,
    String? activePropertyId,
    String? activeTenancyId,
    bool clearActiveTenancyId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return User(
      id: id ?? this.id,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      activePropertyId: activePropertyId ?? this.activePropertyId,
      activeTenancyId:
          clearActiveTenancyId ? null : (activeTenancyId ?? this.activeTenancyId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
