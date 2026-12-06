import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/models.dart';
import '../constants/enums.dart';
import '../utils/date_utils.dart';

class ExcelGenerator {
  ExcelGenerator._();

  /// Builds a multi-sheet Month-End `.xlsx` ledger workbook for [billingMonth] (YYYY-MM).
  static List<int> buildMonthlyLedgerBytes({
    required Property property,
    required String billingMonth,
    required List<Room> rooms,
    required List<MonthlyBill> bills,
    required List<PartialRequest> partialRequests,
    required List<IssueNotice> issuesNotices,
  }) {
    final excel = Excel.createExcel();
    excel.rename('Sheet1', 'Monthly Summary');

    final summarySheet = excel['Monthly Summary'];
    final ledgerSheet = excel['Room-by-Room Payment Ledger'];
    final logSheet = excel['Extensions & Issues Log'];

    final billsByRoom = <String, MonthlyBill>{
      for (final bill in bills) bill.roomId: bill,
    };

    final totalRooms = rooms.length;
    final vacantCount = rooms.where((r) => r.status == RoomStatus.vacant).length;
    final occupiedCount = totalRooms - vacantCount;

    double totalExpected = 0;
    double totalCollected = 0;
    double totalPending = 0;
    double totalCarryForward = 0;

    for (final bill in bills) {
      totalExpected += bill.totalPayable;
      totalCollected += bill.amountPaid;
      totalPending += bill.balancePending;
      totalCarryForward += bill.carryForwardAmount;
    }

    // -------------------------------------------------------------------------
    // SHEET 1: Monthly Summary
    // -------------------------------------------------------------------------
    final summaryRows = <List<CellValue>>[
      [
        TextCellValue('Property Name'),
        TextCellValue(property.name),
      ],
      [
        TextCellValue('Address'),
        TextCellValue('${property.fullAddress}, ${property.locality}, ${property.city}'),
      ],
      [
        TextCellValue('Billing Month'),
        TextCellValue(AppDateUtils.formatBillingMonth(billingMonth)),
      ],
      [
        TextCellValue('Generated On'),
        TextCellValue(AppDateUtils.formatDateTime(DateTime.now())),
      ],
      [TextCellValue(''), TextCellValue('')],
      [
        TextCellValue('Metric'),
        TextCellValue('Value'),
      ],
      [
        TextCellValue('Total Rooms / Units'),
        IntCellValue(totalRooms),
      ],
      [
        TextCellValue('Occupied Units'),
        IntCellValue(occupiedCount),
      ],
      [
        TextCellValue('Vacant Units'),
        IntCellValue(vacantCount),
      ],
      [
        TextCellValue('Total Expected (INR)'),
        DoubleCellValue(totalExpected),
      ],
      [
        TextCellValue('Total Collected (INR)'),
        DoubleCellValue(totalCollected),
      ],
      [
        TextCellValue('Total Pending (INR)'),
        DoubleCellValue(totalPending),
      ],
      [
        TextCellValue('Partial Balances Carried Forward (INR)'),
        DoubleCellValue(totalCarryForward),
      ],
    ];

    for (var r = 0; r < summaryRows.length; r++) {
      for (var c = 0; c < summaryRows[r].length; c++) {
        summarySheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .value = summaryRows[r][c];
      }
    }

    // -------------------------------------------------------------------------
    // SHEET 2: Room-by-Room Payment Ledger (with live =SUM() totals)
    // -------------------------------------------------------------------------
    const ledgerHeaders = [
      'Room No.',
      'Category',
      'Tenant Name',
      'Mobile',
      'Base Rent (INR)',
      'Light Units',
      'Light Bill (INR)',
      'Carry Forward (INR)',
      'Total Payable (INR)',
      'Amount Paid (INR)',
      'Balance Pending (INR)',
      'Status',
      'Due / Extended Date',
      'Delay Days',
      'Paid Date / Mode',
    ];

    for (var c = 0; c < ledgerHeaders.length; c++) {
      ledgerSheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
          .value = TextCellValue(ledgerHeaders[c]);
    }

    final sortedRooms = [...rooms]
      ..sort((a, b) => a.roomNumber.compareTo(b.roomNumber));

    var rowIndex = 1;
    for (final room in sortedRooms) {
      final bill = billsByRoom[room.id];
      final tenantName =
          bill?.tenantName ?? room.currentTenantName ?? 'VACANT';
      final tenantPhone =
          bill?.tenantPhone ?? room.currentTenantPhone ?? '-';
      final baseRent = bill?.baseRent ?? (room.isVacant ? 0.0 : room.monthlyRent);
      final units = bill?.unitsConsumed ?? 0.0;
      final lightAmt = bill?.lightBillAmount ?? 0.0;
      final carryFwd = bill?.carryForwardAmount ?? 0.0;
      final totalPayable = bill?.totalPayable ?? 0.0;
      final amountPaid = bill?.amountPaid ?? 0.0;
      final balancePending = bill?.balancePending ?? 0.0;
      final status = room.isVacant
          ? 'VACANT'
          : (bill?.status.value.toUpperCase() ?? room.status.value.toUpperCase());
      final dueOrExtended = bill != null
          ? AppDateUtils.formatDate(bill.effectiveDueDate)
          : '-';
      final delayDays = bill != null ? bill.overdueDays() : 0;
      final paidInfo = bill?.paidAt != null
          ? '${AppDateUtils.formatDate(bill!.paidAt)} (${bill.paymentMode?.label ?? '-'})'
          : '-';

      final rowCells = <CellValue>[
        TextCellValue(room.roomNumber),
        TextCellValue(room.category.value),
        TextCellValue(tenantName),
        TextCellValue(tenantPhone),
        DoubleCellValue(baseRent),
        DoubleCellValue(units),
        DoubleCellValue(lightAmt),
        DoubleCellValue(carryFwd),
        DoubleCellValue(totalPayable),
        DoubleCellValue(amountPaid),
        DoubleCellValue(balancePending),
        TextCellValue(status),
        TextCellValue(dueOrExtended),
        IntCellValue(delayDays),
        TextCellValue(paidInfo),
      ];

      for (var c = 0; c < rowCells.length; c++) {
        ledgerSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex))
            .value = rowCells[c];
      }
      rowIndex++;
    }

    // Live =SUM() row at bottom of Sheet 2
    if (rowIndex > 1) {
      final lastExcelRow = rowIndex; // 1-based Excel row for data end (header is row 1, data is 2..rowIndex)
      ledgerSheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex))
          .value = TextCellValue('TOTAL');

      final sumColumns = <int, String>{
        4: 'E',
        5: 'F',
        6: 'G',
        7: 'H',
        8: 'I',
        9: 'J',
        10: 'K',
      };
      sumColumns.forEach((colIdx, colLetter) {
        ledgerSheet
            .cell(CellIndex.indexByColumnRow(
                columnIndex: colIdx, rowIndex: rowIndex))
            .value = FormulaCellValue('SUM(${colLetter}2:$colLetter$lastExcelRow)');
      });
    }

    // -------------------------------------------------------------------------
    // SHEET 3: Extensions & Issues Log
    // -------------------------------------------------------------------------
    const logHeaders = [
      'Log Type',
      'Room No.',
      'Tenant Name',
      'Title / Extension Plan',
      'Details / Reason',
      'Proposed / Due Info',
      'Extended Date / Category',
      'Status',
      'Date Logged',
    ];

    for (var c = 0; c < logHeaders.length; c++) {
      logSheet
          .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
          .value = TextCellValue(logHeaders[c]);
    }

    var logRow = 1;
    for (final req in partialRequests) {
      final chosenOpt =
          req.approvedExtensionOption ?? req.requestedExtensionOption;
      final cells = <CellValue>[
        TextCellValue('PARTIAL EXTENSION'),
        TextCellValue(req.roomNumber),
        TextCellValue(req.tenantName),
        TextCellValue(chosenOpt.label),
        TextCellValue('${req.reason}${req.ownerRemark != null ? ' | Owner: ${req.ownerRemark}' : ''}'),
        TextCellValue(
            'Partial: ${req.proposedPartialAmount.toStringAsFixed(0)} | Orig Due: ${AppDateUtils.formatDate(req.originalDueDate)}'),
        TextCellValue(AppDateUtils.formatDate(req.approvedExtendedDueDate)),
        TextCellValue(req.status.value.toUpperCase()),
        TextCellValue(AppDateUtils.formatDateTime(req.createdAt)),
      ];
      for (var c = 0; c < cells.length; c++) {
        logSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: logRow))
            .value = cells[c];
      }
      logRow++;
    }

    for (final issue in issuesNotices) {
      final cells = <CellValue>[
        TextCellValue(issue.type.value.toUpperCase()),
        TextCellValue(issue.roomNumber ?? 'ALL'),
        TextCellValue(issue.tenantName ?? 'Owner'),
        TextCellValue(issue.title),
        TextCellValue(
            '${issue.description}${issue.ownerResponse != null ? ' | Note: ${issue.ownerResponse}' : ''}'),
        TextCellValue('-'),
        TextCellValue(issue.issueCategory?.label ?? '-'),
        TextCellValue(issue.status.value.toUpperCase()),
        TextCellValue(AppDateUtils.formatDateTime(issue.createdAt)),
      ];
      for (var c = 0; c < cells.length; c++) {
        logSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: logRow))
            .value = cells[c];
      }
      logRow++;
    }

    return excel.save() ?? <int>[];
  }

  static Future<File> generateAndShareMonthlyLedger({
    required Property property,
    required String billingMonth,
    required List<Room> rooms,
    required List<MonthlyBill> bills,
    required List<PartialRequest> partialRequests,
    required List<IssueNotice> issuesNotices,
  }) async {
    final bytes = buildMonthlyLedgerBytes(
      property: property,
      billingMonth: billingMonth,
      rooms: rooms,
      bills: bills,
      partialRequests: partialRequests,
      issuesNotices: issuesNotices,
    );

    final safeProp = property.name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = '${safeProp}_Ledger_$billingMonth.xlsx';
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Monthly Rental Ledger ($billingMonth)',
        text: '${property.name} - $billingMonth Rental Ledger (.xlsx)',
      ),
    );
    return file;
  }
}
