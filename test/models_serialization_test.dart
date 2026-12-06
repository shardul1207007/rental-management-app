import 'package:flutter_test/flutter_test.dart';
import 'package:rental_management_app/backend/constants/enums.dart';
import 'package:rental_management_app/backend/utils/validators.dart';
import 'package:rental_management_app/backend/models/models.dart';

void main() {
  group('Validators', () {
    test('normalizes 10-digit Indian phone numbers to E.164', () {
      expect(AppValidators.normalizePhone('9876543210'), '+919876543210');
      expect(AppValidators.normalizePhone('+91 98765-43210'), '+919876543210');
      expect(AppValidators.normalizePhone('09876543210'), '+919876543210');
      expect(AppValidators.validatePhone('9876543210'), isNull);
      expect(AppValidators.validatePhone('12345'), isNotNull);
    });

    test('validates 15-character GSTIN format', () {
      expect(AppValidators.validateGstin('27ABCDE1234F1Z5'), isNull);
      expect(AppValidators.validateGstin('27ABCDE1234F1Z'), isNotNull);
      expect(AppValidators.validateGstin('INVALIDGSTIN123'), isNotNull);
    });
  });

  group('Model Serialization Round-Trips', () {
    final now = DateTime(2026, 12, 3, 10, 30);

    test('User fromMap/toMap round-trip', () {
      final user = User(
        id: 'u1',
        phoneNumber: '+919876543210',
        fullName: 'Ramesh Patil',
        role: UserRole.owner,
        preferredLanguage: 'mr',
        fcmTokens: const ['tok1'],
        activePropertyId: 'p1',
        createdAt: now,
        updatedAt: now,
      );
      final parsed = User.fromMap(user.toMap(), docId: 'u1');
      expect(parsed.id, 'u1');
      expect(parsed.role, UserRole.owner);
      expect(parsed.preferredLanguage, 'mr');
      expect(parsed.fcmTokens, ['tok1']);
    });

    test('Property & Room fromMap/toMap round-trip including Shop fields', () {
      final prop = Property(
        id: 'p1',
        ownerId: 'u1',
        ownerName: 'Ramesh Patil',
        ownerPhone: '+919876543210',
        name: 'Sai Plaza',
        city: 'Pune',
        locality: 'Kothrud',
        fullAddress: 'Plot 12, Paud Road',
        residentialElectricityRate: 9.5,
        commercialElectricityRate: 13.0,
        defaultRentGraceDaysAfterDeposit: 7,
        rentReminderDaysBeforeDue: 4,
        activeCategories: const [RoomCategory.oneBhk, RoomCategory.shop],
        createdAt: now,
        updatedAt: now,
      );
      final parsedProp = Property.fromMap(prop.toMap(), docId: 'p1');
      expect(parsedProp.rateForCategory(RoomCategory.shop), 13.0);
      expect(parsedProp.rateForCategory(RoomCategory.oneBhk), 9.5);
      expect(parsedProp.defaultRentGraceDaysAfterDeposit, 7);
      expect(parsedProp.rentReminderDaysBeforeDue, 4);

      final shopRoom = Room(
        id: 'r1',
        propertyId: 'p1',
        ownerId: 'u1',
        roomNumber: 'Shop-1',
        category: RoomCategory.shop,
        monthlyRent: 24000,
        securityDeposit: 50000,
        carpetAreaSqFt: 400,
        ratePerSqFt: 60,
        shopFrontage: ShopFrontage.mainRoadFacing,
        updatedAt: now,
      );
      final parsedRoom = Room.fromMap(shopRoom.toMap(), docId: 'r1');
      expect(parsedRoom.category, RoomCategory.shop);
      expect(parsedRoom.carpetAreaSqFt, 400);
      expect(parsedRoom.shopFrontage, ShopFrontage.mainRoadFacing);
    });

    test('Tenancy, MonthlyBill, PartialRequest, PropertyRule, IssueNotice, Inquiry round-trips',
        () {
      final tenancy = Tenancy(
        id: 't1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: 'Shop-1',
        roomCategory: RoomCategory.shop,
        ownerId: 'u1',
        tenantName: 'Suresh Traders',
        tenantPhone: '+919988776655',
        nativeAddress: 'Satara',
        emergencyContactName: 'Mahesh',
        emergencyContactPhone: '+919900112233',
        agreementStartDate: now,
        agreementExpiryDate: DateTime(2027, 11, 3),
        agreedMonthlyRent: 24000,
        agreedSecurityDeposit: 50000,
        firstRentGraceDays: 6,
        depositStatus: DepositPaymentStatus.pendingApproval,
        depositPaymentMode: PaymentMode.upi,
        depositPaymentNote: 'UTR998877',
        businessName: 'Suresh Electronics',
        gstNumber: '27ABCDE1234F1Z5',
        aadhaarCardUrl: 'https://example.com/aadhaar.jpg',
        panCardUrl: 'https://example.com/pan.jpg',
        otherDocUrl: 'https://example.com/other.jpg',
        createdAt: now,
        updatedAt: now,
      );
      final parsedTenancy = Tenancy.fromMap(tenancy.toMap(), docId: 't1');
      expect(parsedTenancy.gstNumber, '27ABCDE1234F1Z5');
      expect(parsedTenancy.aadhaarCardUrl, 'https://example.com/aadhaar.jpg');
      expect(parsedTenancy.panCardUrl, 'https://example.com/pan.jpg');
      expect(parsedTenancy.otherDocUrl, 'https://example.com/other.jpg');
      expect(parsedTenancy.depositStatus, DepositPaymentStatus.pendingApproval);
      expect(parsedTenancy.depositPaymentMode, PaymentMode.upi);
      expect(parsedTenancy.depositBalancePending, 50000);
      expect(parsedTenancy.firstRentGraceDays, 6);
      expect(parsedTenancy.hasMovedIn, isFalse);

      final stayDate = DateTime(2026, 12, 6);
      final movedIn = Tenancy.fromMap(
        tenancy.copyWith(moveInDate: stayDate).toMap(),
        docId: 't1',
      );
      expect(movedIn.hasMovedIn, isTrue);
      expect(movedIn.moveInDate, stayDate);

      final bill = MonthlyBill(
        id: 't1_2026-12',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: 'Shop-1',
        roomCategory: RoomCategory.shop,
        tenancyId: 't1',
        ownerId: 'u1',
        tenantName: 'Suresh Traders',
        tenantPhone: '+919988776655',
        billingMonth: '2026-12',
        baseRent: 24000,
        electricityRatePerUnit: 13,
        totalPayable: 24000,
        balancePending: 24000,
        dueDate: DateTime(2026, 12, 5),
        createdAt: now,
        updatedAt: now,
      );
      expect(
        MonthlyBill.fromMap(bill.toMap(), docId: bill.id).billingMonth,
        '2026-12',
      );

      final req = PartialRequest(
        id: 'pr1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: 'Shop-1',
        tenancyId: 't1',
        billId: bill.id,
        billingMonth: '2026-12',
        ownerId: 'u1',
        tenantName: 'Suresh Traders',
        proposedPartialAmount: 15000,
        remainingBalance: 9000,
        requestedExtensionOption: ExtensionOption.plus5Days,
        reason: 'Festival stock payment pending',
        originalDueDate: DateTime(2026, 12, 5),
        createdAt: now,
      );
      expect(
        PartialRequest.fromMap(req.toMap(), docId: 'pr1')
            .requestedExtensionOption,
        ExtensionOption.plus5Days,
      );

      final rule = PropertyRule(
        id: 'rule1',
        propertyId: 'p1',
        ownerId: 'u1',
        title: 'Gate closes at 11 PM',
        description: 'Main gate locked nightly.',
        targetScope: RuleTargetScope.residential,
        createdAt: now,
        updatedAt: now,
      );
      final parsedRule = PropertyRule.fromMap(rule.toMap(), docId: 'rule1');
      expect(parsedRule.appliesToCategory(RoomCategory.oneBhk), isTrue);
      expect(parsedRule.appliesToCategory(RoomCategory.shop), isFalse);

      final issue = IssueNotice(
        id: 'iss1',
        propertyId: 'p1',
        ownerId: 'u1',
        type: IssueNoticeType.issue,
        issueCategory: IssueCategory.plumbing,
        title: 'Tap leaking',
        description: 'Kitchen sink tap drips',
        billingMonth: '2026-12',
        createdAt: now,
        updatedAt: now,
      );
      expect(
        IssueNotice.fromMap(issue.toMap(), docId: 'iss1').issueCategory,
        IssueCategory.plumbing,
      );

      final inquiry = Inquiry(
        id: 'inq1',
        propertyId: 'p1',
        propertyName: 'Sai Plaza',
        roomId: 'r1',
        roomNumber: 'Shop-1',
        roomCategory: RoomCategory.shop,
        ownerId: 'u1',
        seekerName: 'Amit',
        seekerPhone: '+919123456789',
        shopName: 'Amit Medical',
        gstNumber: '27ABCDE1234F1Z5',
        createdAt: now,
        updatedAt: now,
      );
      expect(
        Inquiry.fromMap(inquiry.toMap(), docId: 'inq1').isShopInquiry,
        isTrue,
      );
    });
  });
}
