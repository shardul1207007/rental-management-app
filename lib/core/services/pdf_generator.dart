import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/models.dart';
import '../utils/date_utils.dart';
import 'billing_service.dart';

class PdfGenerator {
  PdfGenerator._();

  static String _inr(num value) => 'INR ${value.toStringAsFixed(2)}';

  /// Generates a formatted A4 Move-Out History & Final Deposit Settlement PDF.
  static Future<Uint8List> generateMoveOutSettlementPdf({
    required Property property,
    required Room room,
    required Tenancy tenancy,
    required List<MonthlyBill> paymentHistory,
    required DepositSettlementCalculation settlement,
    required DateTime moveOutDate,
    String? deductionNotes,
  }) async {
    final doc = pw.Document(
      title: 'Move-Out Settlement - ${room.roomNumber} - ${tenancy.tenantName}',
      author: property.ownerName,
    );

    final sortedBills = [...paymentHistory]
      ..sort((a, b) => a.billingMonth.compareTo(b.billingMonth));

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        header: (context) => _buildHeader(property, room, moveOutDate),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            'Generated on ${AppDateUtils.formatDateTime(DateTime.now())}  |  Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          _sectionTitle('1. Tenant KYC & Tenancy Summary'),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey300),
            cellPadding: const pw.EdgeInsets.all(6),
            headerCount: 0,
            columnWidths: {
              0: const pw.FlexColumnWidth(2.2),
              1: const pw.FlexColumnWidth(3.5),
            },
            data: [
              ['Tenant Full Name', tenancy.tenantName],
              ['Mobile Number', tenancy.tenantPhone],
              ['Native / Permanent Address', tenancy.nativeAddress],
              [
                'Emergency Contact',
                '${tenancy.emergencyContactName} (${tenancy.emergencyContactPhone})',
              ],
              if (tenancy.isShop) ...[
                ['Business / Shop Name', tenancy.businessName ?? '-'],
                ['GSTIN (15-Char)', tenancy.gstNumber ?? '-'],
              ],
              [
                'Unit / Category',
                '${room.roomNumber} (${room.category.value})',
              ],
              [
                'Agreement Period',
                '${AppDateUtils.formatDate(tenancy.agreementStartDate)} to ${AppDateUtils.formatDate(tenancy.agreementExpiryDate)}',
              ],
              ['Actual Move-Out Date', AppDateUtils.formatDate(moveOutDate)],
              [
                'House Rules Accepted At',
                tenancy.rulesAcceptedAt != null
                    ? AppDateUtils.formatDateTime(tenancy.rulesAcceptedAt)
                    : 'Not signed digitally',
              ],
            ],
          ),
          pw.SizedBox(height: 16),
          _sectionTitle('2. Complete Monthly Payment History'),
          pw.SizedBox(height: 6),
          if (sortedBills.isEmpty)
            pw.Text(
              'No monthly bills recorded for this tenancy.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            )
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.blueGrey800),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.all(5),
              headers: const [
                'Month',
                'Base Rent',
                'Light Bill',
                'Carry Fwd',
                'Total',
                'Paid',
                'Mode / Date',
                'Status',
              ],
              data: sortedBills.map((b) {
                final paidInfo = b.paidAt != null
                    ? '${b.paymentMode?.label ?? '-'} (${AppDateUtils.formatDate(b.paidAt)})'
                    : '-';
                return [
                  AppDateUtils.formatBillingMonth(b.billingMonth),
                  _inr(b.baseRent),
                  _inr(b.lightBillAmount),
                  _inr(b.carryForwardAmount),
                  _inr(b.totalPayable),
                  _inr(b.amountPaid),
                  paidInfo,
                  b.status.value.toUpperCase(),
                ];
              }).toList(),
            ),
          pw.SizedBox(height: 16),
          _sectionTitle('3. Itemized Final Deposit Settlement'),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColors.indigo900),
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            cellPadding: const pw.EdgeInsets.all(7),
            headers: const ['Particulars', 'Amount'],
            data: [
              ['Initial Security Deposit Held', _inr(settlement.initialDeposit)],
              ['Less: Unpaid Rent', '- ${_inr(settlement.unpaidRent)}'],
              ['Less: Final Light Bill', '- ${_inr(settlement.finalLightBill)}'],
              [
                'Less: Repair / Painting Deductions${deductionNotes != null && deductionNotes.isNotEmpty ? ' ($deductionNotes)' : ''}',
                '- ${_inr(settlement.repairDeductions)}',
              ],
              ['Total Deductions', '- ${_inr(settlement.totalDeductions)}'],
              [
                settlement.refundableDeposit >= 0
                    ? 'Net Refundable Deposit to Tenant'
                    : 'Net Balance Payable by Tenant',
                _inr(settlement.refundableDeposit.abs()),
              ],
            ],
          ),
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _signatureBox('Owner Signature\n(${property.ownerName})'),
              _signatureBox('Tenant Signature\n(${tenancy.tenantName})'),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader(
    Property property,
    Room room,
    DateTime moveOutDate,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 10),
      margin: const pw.EdgeInsets.only(bottom: 12),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.indigo900)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                property.name.toUpperCase(),
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.indigo900,
                ),
              ),
              pw.Text(
                '${property.fullAddress}, ${property.locality}, ${property.city}',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
              pw.Text(
                'Owner: ${property.ownerName} | ${property.ownerPhone}',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'MOVE-OUT SETTLEMENT',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.indigo900,
                ),
              ),
              pw.Text(
                'Unit: ${room.roomNumber} (${room.category.value})',
                style: const pw.TextStyle(fontSize: 9.5),
              ),
              pw.Text(
                'Date: ${AppDateUtils.formatDate(moveOutDate)}',
                style: const pw.TextStyle(fontSize: 9.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionTitle(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 11.5,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.indigo900,
      ),
    );
  }

  static pw.Widget _signatureBox(String label) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Container(
          width: 170,
          height: 36,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600)),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          label,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 9),
        ),
      ],
    );
  }

  static Future<void> previewAndPrint(Uint8List pdfBytes) async {
    await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
  }

  static Future<File> saveAndSharePdf({
    required Uint8List pdfBytes,
    required String fileName,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(pdfBytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: fileName,
        text: 'Move-out settlement report ($fileName)',
      ),
    );
    return file;
  }
}
