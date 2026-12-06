import 'package:flutter_test/flutter_test.dart';
import 'package:rental_management_app/core/constants/enums.dart';
import 'package:rental_management_app/core/services/billing_service.dart';
import 'package:rental_management_app/core/services/excel_generator.dart';
import 'package:rental_management_app/core/services/pdf_generator.dart';
import 'package:rental_management_app/core/utils/date_utils.dart';
import 'package:rental_management_app/features/discovery/providers/discovery_provider.dart';
import 'package:rental_management_app/models/models.dart';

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

    test('unlocks 1st rent on official Move-In Day after deposit and next rent after 30 days', () {
      final bookingDate = DateTime(2026, 12, 6);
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
        agreementStartDate: bookingDate,
        agreementExpiryDate: DateTime(2027, 11, 6),
        rentDueDay: 5,
        agreedMonthlyRent: 8000,
        agreedSecurityDeposit: 16000,
        createdAt: bookingDate,
        updatedAt: bookingDate,
      );

      // Step 1: Before deposit is paid, first rent is locked
      expect(bookedTenancy.isWaitingForDeposit, isTrue);
      expect(bookedTenancy.hasFirstRentUnlocked(bookingDate), isFalse);

      // Step 2: Deposit verified Dec 6, tenant arrives 3 days later (Dec 9)
      final depositPaidNotMovedIn = bookedTenancy.copyWith(
        depositStatus: DepositPaymentStatus.paid,
        depositPaidAmount: 16000,
        depositVerifiedAt: bookingDate,
      );
      expect(depositPaidNotMovedIn.isWaitingForDeposit, isFalse);
      expect(depositPaidNotMovedIn.isWaitingForMoveIn, isTrue);
      expect(depositPaidNotMovedIn.hasFirstRentUnlocked(DateTime(2026, 12, 8)), isFalse);

      // Step 3: Tenant officially moves in on Dec 9 => Day 1 staying = 1st Month Rent
      final moveInDay = DateTime(2026, 12, 9);
      final movedInTenancy = depositPaidNotMovedIn.copyWith(moveInDate: moveInDay);
      expect(movedInTenancy.hasMovedIn, isTrue);
      expect(movedInTenancy.hasFirstRentUnlocked(DateTime(2026, 12, 8)), isFalse);
      expect(movedInTenancy.hasFirstRentUnlocked(moveInDay), isTrue);
      expect(movedInTenancy.currentCycleIndex(moveInDay), 0);
      expect(movedInTenancy.currentCycleBillId(moveInDay), 't_movein_2026-12');

      final firstDue = movedInTenancy.currentCycleDueDate(moveInDay)!;
      expect(AppDateUtils.dateOnly(firstDue), moveInDay);
      expect(AppDateUtils.daysOverdue(firstDue, moveInDay), 0);
      expect(AppDateUtils.daysOverdue(firstDue, DateTime(2026, 12, 10)), 1);

      // Days 1..29 after move-in (including Jan 1) stay in Cycle 0 (no premature Jan bill)
      expect(movedInTenancy.currentCycleIndex(DateTime(2027, 1, 1)), 0);
      expect(movedInTenancy.currentCycleBillId(DateTime(2027, 1, 1)), 't_movein_2026-12');
      expect(movedInTenancy.nextRentUnlockDate(moveInDay), DateTime(2027, 1, 8));

      // Step 4: After 30 days (Jan 8), Cycle 1 (next rent) opens
      final nextCycleDay = DateTime(2027, 1, 8);
      expect(movedInTenancy.currentCycleIndex(nextCycleDay), 1);
      expect(movedInTenancy.currentCycleBillId(nextCycleDay), 't_movein_2027-01');
      final secondDue = movedInTenancy.currentCycleDueDate(nextCycleDay)!;
      expect(AppDateUtils.daysOverdue(secondDue, nextCycleDay), 0);
      expect(AppDateUtils.daysOverdue(secondDue, DateTime(2027, 1, 9)), 1);

      // Edge case: Jan 1 move-in + 30 days = Jan 31 (same calendar month gets unique cycle ID)
      final janOneTenancy = movedInTenancy.copyWith(moveInDate: DateTime(2027, 1, 1));
      expect(janOneTenancy.currentCycleBillId(DateTime(2027, 1, 1)), 't_movein_2027-01');
      expect(janOneTenancy.currentCycleBillId(DateTime(2027, 1, 31)), 't_movein_2027-01_c2');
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
