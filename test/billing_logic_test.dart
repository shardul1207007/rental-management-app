import 'package:flutter_test/flutter_test.dart';
import 'package:rental_management_app/backend/constants/enums.dart';
import 'package:rental_management_app/backend/services/billing_service.dart';
import 'package:rental_management_app/backend/services/excel_generator.dart';
import 'package:rental_management_app/backend/services/pdf_generator.dart';
import 'package:rental_management_app/backend/utils/date_utils.dart';
import 'package:rental_management_app/backend/providers/discovery_provider.dart';
import 'package:rental_management_app/backend/models/models.dart';

void main() {
  group('Billing & Policy Calculations', () {
    test('calculates metered and flat light bills accurately', () {
      final metered = BillingService.calculateLightBill(
        prevReading: 1200,
        currReading: 1350,
        ratePerUnit: 9.0,
      );
      expect(metered.unitsConsumed, 150);
      expect(metered.amount, 1350);

      final flat = BillingService.calculateLightBill(
        prevReading: 1200,
        currReading: 1200,
        ratePerUnit: 9.0,
        isFlatBill: true,
        flatBillAmount: 850,
      );
      expect(flat.amount, 850);
    });

    test('computes final deposit settlement accurately', () {
      final settlement = BillingService.calculateSettlement(
        initialDeposit: 30000,
        unpaidRent: 5000,
        finalLightBill: 1200,
        repairDeductions: 2500,
      );
      expect(settlement.totalDeductions, 8700);
      expect(settlement.refundableDeposit, 21300);
    });

    test('enforces >= 5 days policy for advance partial payment requests', () {
      final dueDate = DateTime(2026, 12, 10);
      final bill = MonthlyBill(
        id: 'b1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        tenancyId: 't1',
        ownerId: 'o1',
        tenantName: 'Asha',
        tenantPhone: '+919876543210',
        billingMonth: '2026-12',
        baseRent: 10000,
        electricityRatePerUnit: 9,
        lightBillStatus: LightBillStatus.ready,
        totalPayable: 10000,
        balancePending: 10000,
        dueDate: dueDate,
        status: BillStatus.unpaid,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );

      expect(bill.canRequestPartialExtension(DateTime(2026, 12, 5)), isTrue);
      expect(bill.canRequestPartialExtension(DateTime(2026, 12, 4)), isTrue);
      expect(bill.canRequestPartialExtension(DateTime(2026, 12, 6)), isFalse);
    });

    test('shifts overdue counter to extended_due_date after extension approval',
        () {
      final origDue = DateTime(2026, 12, 5);
      final extendedDue = AppDateUtils.computeExtendedDueDate(
        originalDueDate: origDue,
        option: ExtensionOption.plus5Days,
      );

      final bill = MonthlyBill(
        id: 'b1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        tenancyId: 't1',
        ownerId: 'o1',
        tenantName: 'Asha',
        tenantPhone: '+919876543210',
        billingMonth: '2026-12',
        baseRent: 10000,
        electricityRatePerUnit: 9,
        lightBillStatus: LightBillStatus.ready,
        totalPayable: 10000,
        balancePending: 5000,
        dueDate: origDue,
        extendedDueDate: extendedDue,
        status: BillStatus.partial,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );

      expect(bill.overdueDays(DateTime(2026, 12, 8)), 0);
      expect(bill.overdueDays(DateTime(2026, 12, 12)), 2);
    });

    test('unlocks month rent right after deposit with owner-configurable day limit (default 5 days)', () {
      final depositDay = DateTime(2026, 12, 6);
      final bookedTenancy = Tenancy(
        id: 't_movein',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        ownerId: 'o1',
        tenantName: 'Asha',
        tenantPhone: '+919876543210',
        nativeAddress: 'Pune',
        emergencyContactName: 'Ravi',
        emergencyContactPhone: '+919876543211',
        agreementStartDate: depositDay,
        agreementExpiryDate: DateTime(2027, 11, 6),
        rentDueDay: 5,
        firstRentGraceDays: 5,
        agreedMonthlyRent: 8000,
        agreedSecurityDeposit: 16000,
        createdAt: depositDay,
        updatedAt: depositDay,
      );

      // Step 1: Before deposit is paid, monthly rent is locked
      expect(bookedTenancy.isWaitingForDeposit, isTrue);
      expect(bookedTenancy.hasFirstRentUnlocked(depositDay), isFalse);

      // Step 2: As soon as tenant submits deposit payment proof, Pay Rent unlocks immediately with 5-day due window
      final submittedDeposit = bookedTenancy.copyWith(
        depositStatus: DepositPaymentStatus.pendingApproval,
        depositPaidAt: depositDay,
      );
      expect(submittedDeposit.isDepositSubmitted, isTrue);
      expect(submittedDeposit.isDepositSubmittedOrPaid, isTrue);
      expect(submittedDeposit.isWaitingForDeposit, isFalse);
      expect(submittedDeposit.hasFirstRentUnlocked(depositDay), isTrue);
      expect(
        AppDateUtils.dateOnly(submittedDeposit.dueDateForBillingMonth(2026, 12)),
        DateTime(2026, 12, 11),
      );

      // Step 3: Deposit verified Dec 6 => Month rent remains unlocked with 5-day due limit (Dec 11)
      final paidDeposit = bookedTenancy.copyWith(
        depositStatus: DepositPaymentStatus.paid,
        depositPaidAmount: 16000,
        depositVerifiedAt: depositDay,
      );
      expect(paidDeposit.isWaitingForDeposit, isFalse);
      expect(paidDeposit.hasFirstRentUnlocked(depositDay), isTrue);

      final decDue = paidDeposit.dueDateForBillingMonth(2026, 12);
      expect(AppDateUtils.dateOnly(decDue), DateTime(2026, 12, 11));
      expect(AppDateUtils.daysOverdue(decDue, DateTime(2026, 12, 6)), 0);
      expect(AppDateUtils.daysOverdue(decDue, DateTime(2026, 12, 11)), 0);
      expect(AppDateUtils.daysOverdue(decDue, DateTime(2026, 12, 12)), 1);

      // Even before electricity meter reading is entered (`awaitingReading`),
      // the bill counts overdue days after the 5-day limit expires and shows days left until then.
      final firstBill = MonthlyBill(
        id: 't_movein_2026-12',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        tenancyId: 't_movein',
        ownerId: 'o1',
        tenantName: 'Asha',
        tenantPhone: '+919876543210',
        billingMonth: '2026-12',
        baseRent: 8000,
        electricityRatePerUnit: 9,
        lightBillStatus: LightBillStatus.awaitingReading,
        totalPayable: 8000,
        balancePending: 8000,
        dueDate: decDue,
        status: BillStatus.awaitingReading,
        createdAt: depositDay,
        updatedAt: depositDay,
      );
      expect(firstBill.daysUntilDue(DateTime(2026, 12, 6)), 5);
      expect(firstBill.daysUntilDue(DateTime(2026, 12, 11)), 0);
      expect(firstBill.overdueDays(DateTime(2026, 12, 11)), 0);
      expect(firstBill.isOverdue(DateTime(2026, 12, 11)), isFalse);
      expect(firstBill.overdueDays(DateTime(2026, 12, 12)), 1);
      expect(firstBill.isOverdue(DateTime(2026, 12, 12)), isTrue);

      // Next month uses rentDueDay (5th of Jan)
      final janDue = paidDeposit.dueDateForBillingMonth(2027, 1);
      expect(AppDateUtils.dateOnly(janDue), DateTime(2027, 1, 5));

      // Step 4: Custom owner day limit (e.g. 8 days after deposit => Dec 14)
      final customGrace = paidDeposit.copyWith(firstRentGraceDays: 8);
      final customDue = customGrace.dueDateForBillingMonth(2026, 12);
      expect(AppDateUtils.dateOnly(customDue), DateTime(2026, 12, 14));
      expect(AppDateUtils.daysOverdue(customDue, DateTime(2026, 12, 14)), 0);
      expect(AppDateUtils.daysOverdue(customDue, DateTime(2026, 12, 15)), 1);
    });

    test('identifies bills eligible for owner rent reminder before 5 days', () {
      final dueDate = DateTime(2026, 12, 11, 23, 59, 59);
      final openBill = MonthlyBill(
        id: 'rem_1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        tenancyId: 't1',
        ownerId: 'o1',
        tenantName: 'Asha',
        tenantPhone: '+919876543210',
        billingMonth: '2026-12',
        baseRent: 9000,
        electricityRatePerUnit: 9,
        lightBillStatus: LightBillStatus.awaitingReading,
        totalPayable: 9000,
        balancePending: 9000,
        dueDate: dueDate,
        status: BillStatus.awaitingReading,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );

      // 6 days before due -> outside 5-day reminder window
      expect(
        BillingService.isBillEligibleForReminder(
          openBill,
          daysBeforeDue: 5,
          now: DateTime(2026, 12, 5),
        ),
        isFalse,
      );
      // 5 days before due -> eligible
      expect(
        BillingService.isBillEligibleForReminder(
          openBill,
          daysBeforeDue: 5,
          now: DateTime(2026, 12, 6),
        ),
        isTrue,
      );
      // Custom 3-day reminder lead -> false at 5 days left, true at 3 days left
      expect(
        BillingService.isBillEligibleForReminder(
          openBill,
          daysBeforeDue: 3,
          now: DateTime(2026, 12, 6),
        ),
        isFalse,
      );
      expect(
        BillingService.isBillEligibleForReminder(
          openBill,
          daysBeforeDue: 3,
          now: DateTime(2026, 12, 8),
        ),
        isTrue,
      );
      // Already overdue -> still eligible for owner reminder
      expect(
        BillingService.isBillEligibleForReminder(
          openBill,
          daysBeforeDue: 5,
          now: DateTime(2026, 12, 12),
        ),
        isTrue,
      );
      // Pending verification or paid bills -> not eligible
      expect(
        BillingService.isBillEligibleForReminder(
          openBill.copyWith(status: BillStatus.pendingApproval),
          daysBeforeDue: 5,
          now: DateTime(2026, 12, 8),
        ),
        isFalse,
      );
      expect(
        BillingService.isBillEligibleForReminder(
          openBill.copyWith(status: BillStatus.paid, balancePending: 0),
          daysBeforeDue: 5,
          now: DateTime(2026, 12, 8),
        ),
        isFalse,
      );
    });
  });

  group('Discovery Filters & Document Generators', () {
    test('DiscoveryProvider hides occupied rooms and filters accurately', () {
      final now = DateTime(2026, 12, 3);
      final rooms = [
        Room(
          id: '1',
          propertyId: 'p1',
          ownerId: 'o1',
          roomNumber: '101',
          category: RoomCategory.oneBhk,
          monthlyRent: 9000,
          securityDeposit: 18000,
          status: RoomStatus.vacant,
          propertyName: 'Sai Residency',
          city: 'Pune',
          locality: 'Wakad',
          isPublicListed: true,
          updatedAt: now,
        ),
        Room(
          id: '2',
          propertyId: 'p1',
          ownerId: 'o1',
          roomNumber: '102',
          category: RoomCategory.oneBhk,
          monthlyRent: 9500,
          securityDeposit: 18000,
          status: RoomStatus.paid, // occupied -> must be hidden
          propertyName: 'Sai Residency',
          city: 'Pune',
          locality: 'Wakad',
          isPublicListed: true,
          updatedAt: now,
        ),
        Room(
          id: '3',
          propertyId: 'p1',
          ownerId: 'o1',
          roomNumber: 'Shop-1',
          category: RoomCategory.shop,
          monthlyRent: 22000,
          securityDeposit: 50000,
          status: RoomStatus.noticeGiven,
          expectedVacateDate: DateTime(2027, 1, 2),
          propertyName: 'Sai Residency',
          city: 'Pune',
          locality: 'Wakad',
          isPublicListed: true,
          updatedAt: now,
        ),
      ];

      final provider = DiscoveryProvider();
      expect(provider.applyFilters(rooms).map((r) => r.id), ['1', '3']);

      provider.setCategory(RoomCategory.shop);
      expect(provider.applyFilters(rooms).map((r) => r.id), ['3']);

      provider.setCategory(null);
      provider.setAvailability(AvailabilityFilter.immediate);
      expect(provider.applyFilters(rooms).map((r) => r.id), ['1']);
    });

    test('generates valid Move-Out Settlement PDF & multi-sheet Excel bytes',
        () async {
      final now = DateTime(2026, 12, 3);
      final property = Property(
        id: 'p1',
        ownerId: 'o1',
        ownerName: 'Owner',
        ownerPhone: '+919876543210',
        name: 'Sai Residency',
        city: 'Pune',
        locality: 'Kothrud',
        fullAddress: 'Plot 5',
        residentialElectricityRate: 9,
        commercialElectricityRate: 12,
        createdAt: now,
        updatedAt: now,
      );
      final room = Room(
        id: 'r1',
        propertyId: 'p1',
        ownerId: 'o1',
        roomNumber: '101',
        category: RoomCategory.oneBhk,
        monthlyRent: 10000,
        securityDeposit: 20000,
        status: RoomStatus.paid,
        updatedAt: now,
      );
      final tenancy = Tenancy(
        id: 't1',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        ownerId: 'o1',
        tenantName: 'Rahul',
        tenantPhone: '+919988776655',
        nativeAddress: 'Nashik',
        emergencyContactName: 'Priya',
        emergencyContactPhone: '+919900112233',
        agreementStartDate: DateTime(2026, 1, 1),
        agreementExpiryDate: DateTime(2026, 12, 1),
        agreedMonthlyRent: 10000,
        agreedSecurityDeposit: 20000,
        rulesAcceptedAt: DateTime(2026, 1, 1, 10, 0),
        createdAt: now,
        updatedAt: now,
      );
      final bill = MonthlyBill(
        id: 't1_2026-12',
        propertyId: 'p1',
        roomId: 'r1',
        roomNumber: '101',
        roomCategory: RoomCategory.oneBhk,
        tenancyId: 't1',
        ownerId: 'o1',
        tenantName: 'Rahul',
        tenantPhone: '+919988776655',
        billingMonth: '2026-12',
        baseRent: 10000,
        unitsConsumed: 100,
        electricityRatePerUnit: 9,
        lightBillAmount: 900,
        lightBillStatus: LightBillStatus.ready,
        totalPayable: 10900,
        amountPaid: 10900,
        balancePending: 0,
        dueDate: DateTime(2026, 12, 5),
        status: BillStatus.paid,
        paymentMode: PaymentMode.upi,
        paidAt: now,
        createdAt: now,
        updatedAt: now,
      );

      final pdfBytes = await PdfGenerator.generateMoveOutSettlementPdf(
        property: property,
        room: room,
        tenancy: tenancy,
        paymentHistory: [bill],
        settlement: BillingService.calculateSettlement(
          initialDeposit: 20000,
          unpaidRent: 0,
          finalLightBill: 450,
          repairDeductions: 1000,
        ),
        moveOutDate: now,
      );
      expect(pdfBytes.length, greaterThan(500));
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

      final xlsxBytes = ExcelGenerator.buildMonthlyLedgerBytes(
        property: property,
        billingMonth: '2026-12',
        rooms: [room],
        bills: [bill],
        partialRequests: const [],
        issuesNotices: const [],
      );
      expect(xlsxBytes.length, greaterThan(500));
      // XLSX files are ZIP archives starting with PK
      expect(xlsxBytes.take(2).toList(), [0x50, 0x4B]);
    });
  });
}
