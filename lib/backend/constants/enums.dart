enum UserRole {
  owner('owner'),
  tenant('tenant');

  const UserRole(this.value);
  final String value;

  static UserRole fromString(String? value) {
    return UserRole.values.firstWhere(
      (e) => e.value == value,
      orElse: () => UserRole.tenant,
    );
  }
}

enum RoomCategory {
  single('Single'),
  oneRk('1RK'),
  oneBhk('1BHK'),
  twoBhk('2BHK'),
  shop('Shop');

  const RoomCategory(this.value);
  final String value;

  bool get isCommercial => this == RoomCategory.shop;
  bool get isResidential => this != RoomCategory.shop;

  static RoomCategory fromString(String? value) {
    return RoomCategory.values.firstWhere(
      (e) => e.value.toLowerCase() == value?.toLowerCase(),
      orElse: () => RoomCategory.single,
    );
  }
}

enum ShopFrontage {
  mainRoadFacing('main_road_facing', 'Main Road Facing'),
  cornerShop('corner_shop', 'Corner Shop'),
  insideComplex('inside_complex', 'Inside Complex');

  const ShopFrontage(this.value, this.label);
  final String value;
  final String label;

  static ShopFrontage fromString(String? value) {
    return ShopFrontage.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ShopFrontage.mainRoadFacing,
    );
  }
}

enum RoomStatus {
  vacant('vacant'),
  due('due'),
  paid('paid'),
  pendingApproval('pending_approval'),
  overdue('overdue'),
  noticeGiven('notice_given');

  const RoomStatus(this.value);
  final String value;

  bool get isAvailableForDiscovery =>
      this == RoomStatus.vacant || this == RoomStatus.noticeGiven;

  static RoomStatus fromString(String? value) {
    return RoomStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => RoomStatus.vacant,
    );
  }
}

enum TenancyStatus {
  active('active'),
  noticeGiven('notice_given'),
  ended('ended');

  const TenancyStatus(this.value);
  final String value;

  bool get isCurrent =>
      this == TenancyStatus.active || this == TenancyStatus.noticeGiven;

  static TenancyStatus fromString(String? value) {
    return TenancyStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TenancyStatus.active,
    );
  }
}

enum LightBillStatus {
  awaitingReading('awaiting_reading'),
  ready('ready');

  const LightBillStatus(this.value);
  final String value;

  static LightBillStatus fromString(String? value) {
    return LightBillStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => LightBillStatus.awaitingReading,
    );
  }
}

enum BillStatus {
  awaitingReading('awaiting_reading'),
  unpaid('unpaid'),
  partial('partial'),
  pendingApproval('pending_approval'),
  paid('paid'),
  rejected('rejected');

  const BillStatus(this.value);
  final String value;

  static BillStatus fromString(String? value) {
    return BillStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => BillStatus.unpaid,
    );
  }
}

enum PaymentMode {
  upi('upi', 'UPI'),
  cash('cash', 'Cash'),
  bankTransfer('bank_transfer', 'Bank Transfer');

  const PaymentMode(this.value, this.label);
  final String value;
  final String label;

  static PaymentMode fromString(String? value) {
    return PaymentMode.values.firstWhere(
      (e) => e.value == value,
      orElse: () => PaymentMode.upi,
    );
  }
}

enum ExtensionOption {
  plus5Days('plus_5_days', '+5 Days', 5),
  plus10Days('plus_10_days', '+10 Days', 10),
  carryForward('carry_forward', 'Carry Forward to Next Month', 0);

  const ExtensionOption(this.value, this.label, this.days);
  final String value;
  final String label;
  final int days;

  static ExtensionOption fromString(String? value) {
    return ExtensionOption.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ExtensionOption.plus5Days,
    );
  }
}

enum PartialRequestStatus {
  pending('pending'),
  approved('approved'),
  modifiedApproved('modified_approved'),
  declined('declined');

  const PartialRequestStatus(this.value);
  final String value;

  bool get isApproved =>
      this == PartialRequestStatus.approved ||
      this == PartialRequestStatus.modifiedApproved;

  static PartialRequestStatus fromString(String? value) {
    return PartialRequestStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => PartialRequestStatus.pending,
    );
  }
}

enum RuleTargetScope {
  all('all', 'All Units'),
  residential('residential', 'Residential Only'),
  shop('shop', 'Commercial Shops Only');

  const RuleTargetScope(this.value, this.label);
  final String value;
  final String label;

  static RuleTargetScope fromString(String? value) {
    return RuleTargetScope.values.firstWhere(
      (e) => e.value == value,
      orElse: () => RuleTargetScope.all,
    );
  }
}

enum IssueNoticeType {
  issue('issue'),
  broadcast('broadcast'),
  vacateNotice('vacate_notice'),
  kycDocument('kyc_document'),
  rentReminder('rent_reminder');

  const IssueNoticeType(this.value);
  final String value;

  static IssueNoticeType fromString(String? value) {
    return IssueNoticeType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => IssueNoticeType.issue,
    );
  }
}

enum TenantDocumentType {
  aadhaar('aadhaar', 'Aadhaar Card'),
  pan('pan', 'PAN Card'),
  other('other', 'Other KYC Document');

  const TenantDocumentType(this.value, this.label);
  final String value;
  final String label;

  static TenantDocumentType fromString(String? value) {
    return TenantDocumentType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TenantDocumentType.other,
    );
  }
}

enum IssueCategory {
  water('water', 'Water'),
  electricity('electricity', 'Electricity'),
  plumbing('plumbing', 'Plumbing'),
  lockDoor('lock_door', 'Lock/Door'),
  other('other', 'Other');

  const IssueCategory(this.value, this.label);
  final String value;
  final String label;

  static IssueCategory fromString(String? value) {
    return IssueCategory.values.firstWhere(
      (e) => e.value == value,
      orElse: () => IssueCategory.other,
    );
  }
}

enum IssueStatus {
  open('open', 'Open'),
  inProgress('in_progress', 'In Progress'),
  resolved('resolved', 'Resolved');

  const IssueStatus(this.value, this.label);
  final String value;
  final String label;

  static IssueStatus fromString(String? value) {
    return IssueStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => IssueStatus.open,
    );
  }
}

enum InquiryStatus {
  newInquiry('new', 'New'),
  contacted('contacted', 'Contacted'),
  onboarded('onboarded', 'Onboarded'),
  closed('closed', 'Closed');

  const InquiryStatus(this.value, this.label);
  final String value;
  final String label;

  static InquiryStatus fromString(String? value) {
    return InquiryStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => InquiryStatus.newInquiry,
    );
  }
}

enum DepositPaymentStatus {
  unpaid('unpaid', 'Pending'),
  pendingApproval('pending_approval', 'Pending Approval'),
  paid('paid', 'Paid'),
  rejected('rejected', 'Rejected');

  const DepositPaymentStatus(this.value, this.label);
  final String value;
  final String label;

  static DepositPaymentStatus fromString(String? value) {
    return DepositPaymentStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => DepositPaymentStatus.unpaid,
    );
  }
}
