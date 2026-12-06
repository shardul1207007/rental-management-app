import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class PropertyRule {
  const PropertyRule({
    required this.id,
    required this.propertyId,
    required this.ownerId,
    required this.title,
    required this.description,
    this.targetScope = RuleTargetScope.all,
    this.sortOrder = 0,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String propertyId;
  final String ownerId;
  final String title;
  final String description;
  final RuleTargetScope targetScope;
  final int sortOrder;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool appliesToCategory(RoomCategory category) {
    switch (targetScope) {
      case RuleTargetScope.all:
        return true;
      case RuleTargetScope.residential:
        return category.isResidential;
      case RuleTargetScope.shop:
        return category.isCommercial;
    }
  }

  factory PropertyRule.fromMap(Map<String, dynamic> map, {String? docId}) {
    return PropertyRule(
      id: docId ?? (map['id'] as String? ?? ''),
      propertyId: map['property_id'] as String? ?? '',
      ownerId: map['owner_id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      targetScope: RuleTargetScope.fromString(map['target_scope'] as String?),
      sortOrder: ModelParseUtils.parseInt(map['sort_order']),
      isActive: map['is_active'] as bool? ?? true,
      createdAt: ModelParseUtils.parseDate(map['created_at']),
      updatedAt: ModelParseUtils.parseDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'property_id': propertyId,
      'owner_id': ownerId,
      'title': title,
      'description': description,
      'target_scope': targetScope.value,
      'sort_order': sortOrder,
      'is_active': isActive,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
      'updated_at': ModelParseUtils.toTimestamp(updatedAt),
    };
  }

  PropertyRule copyWith({
    String? id,
    String? title,
    String? description,
    RuleTargetScope? targetScope,
    int? sortOrder,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return PropertyRule(
      id: id ?? this.id,
      propertyId: propertyId,
      ownerId: ownerId,
      title: title ?? this.title,
      description: description ?? this.description,
      targetScope: targetScope ?? this.targetScope,
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
