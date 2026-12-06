import '../core/constants/enums.dart';
import 'model_parse_utils.dart';

class ArchivedSettlement {
  const ArchivedSettlement({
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
    required this.moveInDate,
    required this.moveOutDate,
    required this.moveOutYear,
    required this.initialDeposit,
    required this.unpaidRent,
    required this.finalLightBill,
    required this.repairDeductions,
    required this.refundableDeposit,
    this.deductionNotes,
    required this.pdfUrl,
    required this.createdAt,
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
  final DateTime moveInDate;
  final DateTime moveOutDate;
  final int moveOutYear;
  final double initialDeposit;
  final double unpaidRent;
  final double finalLightBill;
  final double repairDeductions;
  final double refundableDeposit;
  final String? deductionNotes;
  final String pdfUrl;
  final DateTime createdAt;

  factory ArchivedSettlement.fromMap(
    Map<String, dynamic> map, {
    String? docId,
  }) {
    return ArchivedSettlement(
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
      moveInDate: ModelParseUtils.parseDate(map['move_in_date']),
      moveOutDate: ModelParseUtils.parseDate(map['move_out_date']),
      moveOutYear: ModelParseUtils.parseInt(
        map['move_out_year'],
        DateTime.now().year,
      ),
      initialDeposit: ModelParseUtils.parseDouble(map['initial_deposit']),
      unpaidRent: ModelParseUtils.parseDouble(map['unpaid_rent']),
      finalLightBill: ModelParseUtils.parseDouble(map['final_light_bill']),
      repairDeductions: ModelParseUtils.parseDouble(map['repair_deductions']),
      refundableDeposit: ModelParseUtils.parseDouble(map['refundable_deposit']),
      deductionNotes: map['deduction_notes'] as String?,
      pdfUrl: map['pdf_url'] as String? ?? '',
      createdAt: ModelParseUtils.parseDate(map['created_at']),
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
      'move_in_date': ModelParseUtils.toTimestamp(moveInDate),
      'move_out_date': ModelParseUtils.toTimestamp(moveOutDate),
      'move_out_year': moveOutYear,
      'initial_deposit': initialDeposit,
      'unpaid_rent': unpaidRent,
      'final_light_bill': finalLightBill,
      'repair_deductions': repairDeductions,
      'refundable_deposit': refundableDeposit,
      'deduction_notes': deductionNotes,
      'pdf_url': pdfUrl,
      'created_at': ModelParseUtils.toTimestamp(createdAt),
    };
  }
}
