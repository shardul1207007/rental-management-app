import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/billing_service.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/services/pdf_generator.dart';
import '../../../backend/services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/models/models.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/loading_overlay.dart';
import '../../widgets/network_image_viewer.dart';

class VacateSettlementScreen extends StatefulWidget {
  const VacateSettlementScreen({
    super.key,
    required this.property,
    required this.room,
    required this.tenancy,
    required this.bills,
  });

  final Property property;
  final Room room;
  final Tenancy tenancy;
  final List<MonthlyBill> bills;

  @override
  State<VacateSettlementScreen> createState() => _VacateSettlementScreenState();
}

class _VacateSettlementScreenState extends State<VacateSettlementScreen> {
  final _unpaidRentCtrl = TextEditingController();
  final _finalLightCtrl = TextEditingController(text: '0');
  final _repairCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();

  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    final unpaid = widget.bills.fold<double>(
      0,
      (sum, b) => sum + b.balancePending,
    );
    _unpaidRentCtrl.text = unpaid.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _unpaidRentCtrl.dispose();
    _finalLightCtrl.dispose();
    _repairCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DepositSettlementCalculation get _calc {
    return BillingService.calculateSettlement(
      initialDeposit: widget.tenancy.agreedSecurityDeposit,
      unpaidRent: double.tryParse(_unpaidRentCtrl.text.trim()) ?? 0,
      finalLightBill: double.tryParse(_finalLightCtrl.text.trim()) ?? 0,
      repairDeductions: double.tryParse(_repairCtrl.text.trim()) ?? 0,
    );
  }

  Future<void> _confirmMoveOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Confirm Move-Out & Archive',
      message:
          'This will generate the A4 Settlement PDF, archive the tenancy, and reset ${widget.room.roomNumber} to VACANT.',
      confirmLabel: 'Confirm Vacate',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();
      final moveOutDate = DateTime.now();
      final calc = _calc;

      final pdfBytes = await PdfGenerator.generateMoveOutSettlementPdf(
        property: widget.property,
        room: widget.room,
        tenancy: widget.tenancy,
        paymentHistory: widget.bills,
        settlement: calc,
        moveOutDate: moveOutDate,
        deductionNotes: _notesCtrl.text.trim(),
      );

      final fileName =
          '${widget.room.roomNumber}_${widget.tenancy.id}_settlement.pdf';
      final pdfUrl = await storage.uploadBytes(
        bytes: pdfBytes,
        storagePath:
            'archives/${widget.property.id}/${moveOutDate.year}/$fileName',
        contentType: 'application/pdf',
      );

      await firestore.completeMoveOutAndArchive(
        tenancy: widget.tenancy,
        unpaidRent: calc.unpaidRent,
        finalLightBill: calc.finalLightBill,
        repairDeductions: calc.repairDeductions,
        deductionNotes: _notesCtrl.text.trim(),
        uploadedPdfUrl: pdfUrl,
      );

      if (!mounted) return;
      setState(() => _isBusy = false);

      await PdfGenerator.previewAndPrint(pdfBytes);
      if (mounted) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Move-out failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final calc = _calc;

    return LoadingOverlay(
      isLoading: _isBusy,
      message: 'Generating A4 Settlement PDF & archiving...',
      child: Scaffold(
        appBar: AppBar(
          title: Text('Vacate & Settle — ${widget.room.roomNumber}'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Move-In Condition Photos (Compare Before Settlement)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            if (widget.tenancy.moveInPhotoUrls.isEmpty)
              const Text('No move-in photos recorded.')
            else
              SizedBox(
                height: 100,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.tenancy.moveInPhotoUrls.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) => NetworkImageThumbnail(
                    imageUrl: widget.tenancy.moveInPhotoUrls[idx],
                    caption: 'Move-In Condition ${idx + 1}',
                  ),
                ),
              ),
            const SizedBox(height: 18),
            const Text(
              'Final Deposit Settlement Calculator',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _unpaidRentCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Unpaid Rent Balance (₹)'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _finalLightCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Final Light Bill (₹)'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _repairCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Repair / Painting Deductions (₹)',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Deduction Remarks (Optional)',
              ),
            ),
            const SizedBox(height: 16),
            Card(
              color: AppTheme.creamSubtle.withValues(alpha: 0.65),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _row(
                      'Initial Deposit',
                      CurrencyFormatter.format(calc.initialDeposit),
                    ),
                    _row(
                      'Total Deductions',
                      '- ${CurrencyFormatter.format(calc.totalDeductions)}',
                    ),
                    const Divider(),
                    _row(
                      calc.refundableDeposit >= 0
                          ? 'Refundable Deposit'
                          : 'Balance Due from Tenant',
                      CurrencyFormatter.format(calc.refundableDeposit.abs()),
                      bold: true,
                      color: calc.refundableDeposit >= 0
                          ? AppTheme.paidGreen
                          : AppTheme.overdueRed,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.overdueRed,
              ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Confirm Move-Out, Archive PDF & Vacate'),
              onPressed: _isBusy ? null : _confirmMoveOut,
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k),
          Text(
            v,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 16 : 14,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
