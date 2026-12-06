import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/billing_service.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/services/storage_service.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class MeterReadingScreen extends StatefulWidget {
  const MeterReadingScreen({
    super.key,
    required this.property,
    required this.bill,
  });

  final Property property;
  final MonthlyBill bill;

  @override
  State<MeterReadingScreen> createState() => _MeterReadingScreenState();
}

class _MeterReadingScreenState extends State<MeterReadingScreen> {
  final _prevCtrl = TextEditingController();
  final _currCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _flatAmountCtrl = TextEditingController();
  final _picker = ImagePicker();

  bool _isFlatBill = false;
  XFile? _meterPhoto;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _prevCtrl.text = widget.bill.meterPrevReading.toStringAsFixed(0);
    _currCtrl.text = widget.bill.meterCurrReading.toStringAsFixed(0);
    _rateCtrl.text = widget.bill.electricityRatePerUnit.toStringAsFixed(2);
    _isFlatBill = widget.bill.isFlatLightBill;
    if (_isFlatBill) {
      _flatAmountCtrl.text = widget.bill.lightBillAmount.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _prevCtrl.dispose();
    _currCtrl.dispose();
    _rateCtrl.dispose();
    _flatAmountCtrl.dispose();
    super.dispose();
  }

  LightBillCalculation get _previewCalc {
    final prev = double.tryParse(_prevCtrl.text.trim()) ?? 0;
    final curr = double.tryParse(_currCtrl.text.trim()) ?? 0;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 0;
    final flat = double.tryParse(_flatAmountCtrl.text.trim()) ?? 0;
    return BillingService.calculateLightBill(
      prevReading: prev,
      currReading: curr,
      ratePerUnit: rate,
      isFlatBill: _isFlatBill,
      flatBillAmount: flat,
    );
  }

  Future<void> _saveReading() async {
    final prev = double.tryParse(_prevCtrl.text.trim()) ?? 0;
    final curr = double.tryParse(_currCtrl.text.trim()) ?? 0;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 0;
    final flat = double.tryParse(_flatAmountCtrl.text.trim()) ?? 0;

    if (!_isFlatBill && curr < prev) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Current reading cannot be less than previous reading.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();
      String? photoUrl;
      if (_meterPhoto != null) {
        photoUrl = await storage.uploadXFile(
          file: _meterPhoto!,
          storagePath:
              'tenancies/${widget.property.id}/meter_${widget.bill.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
      }

      await firestore.saveMeterReadingAndUnlockBill(
            bill: widget.bill,
            prevReading: prev,
            currReading: curr,
            ratePerUnit: rate,
            isFlatBill: _isFlatBill,
            flatBillAmount: flat,
            meterPhotoUrl: photoUrl,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Light bill saved & tenant notified!'),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _previewCalc;
    final total =
        widget.bill.baseRent + widget.bill.carryForwardAmount + preview.amount;

    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Unlocking monthly bill...',
      child: Scaffold(
        appBar: AppBar(
          title: Text('Meter Reading — ${widget.bill.roomNumber}'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Direct Flat MSEB Bill Entry'),
              subtitle: const Text(
                'Enable if entering a flat electricity bill instead of sub-meter units',
              ),
              value: _isFlatBill,
              onChanged: (v) => setState(() => _isFlatBill = v),
            ),
            const SizedBox(height: 12),
            if (!_isFlatBill) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _prevCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Previous Reading',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _currCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Current Reading',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _rateCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText:
                      'Rate per Unit (${widget.bill.roomCategory.isCommercial ? 'Shop' : 'Residential'} ₹)',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ] else ...[
              TextField(
                controller: _flatAmountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Flat MSEB Bill Amount (₹)',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              icon: const Icon(Icons.camera_alt_outlined),
              label: Text(
                _meterPhoto == null
                    ? 'Capture / Upload Meter Photo (Optional)'
                    : 'Meter Photo Attached',
              ),
              onPressed: () async {
                final picked = await _picker.pickImage(
                  source: ImageSource.camera,
                  imageQuality: 75,
                );
                if (picked != null) setState(() => _meterPhoto = picked);
              },
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _row(
                      'Units Consumed',
                      '${preview.unitsConsumed.toStringAsFixed(1)} kWh',
                    ),
                    _row(
                      'Calculated Light Bill',
                      CurrencyFormatter.format(preview.amount),
                    ),
                    _row(
                      'Base Rent',
                      CurrencyFormatter.format(widget.bill.baseRent),
                    ),
                    if (widget.bill.carryForwardAmount > 0)
                      _row(
                        'Carry Forward',
                        CurrencyFormatter.format(widget.bill.carryForwardAmount),
                      ),
                    const Divider(),
                    _row(
                      'Total Payable Bill',
                      CurrencyFormatter.format(total),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _isSaving ? null : _saveReading,
              child: const Text('Save Reading & Notify Tenant'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v, {bool bold = false}) {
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
            ),
          ),
        ],
      ),
    );
  }
}
