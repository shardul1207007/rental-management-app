import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/services/storage_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class SubmitPaymentScreen extends StatefulWidget {
  const SubmitPaymentScreen({
    super.key,
    required MonthlyBill this.bill,
    this.amountOverride,
  })  : tenancy = null,
        isLightBillOnly = false;

  const SubmitPaymentScreen.lightBill({
    super.key,
    required MonthlyBill this.bill,
    this.amountOverride,
  })  : tenancy = null,
        isLightBillOnly = true;

  const SubmitPaymentScreen.deposit({
    super.key,
    required Tenancy this.tenancy,
  })  : bill = null,
        amountOverride = null,
        isLightBillOnly = false;

  final MonthlyBill? bill;
  final Tenancy? tenancy;
  final double? amountOverride;
  final bool isLightBillOnly;

  bool get isDeposit => tenancy != null;

  @override
  State<SubmitPaymentScreen> createState() => _SubmitPaymentScreenState();
}

class _SubmitPaymentScreenState extends State<SubmitPaymentScreen> {
  final _noteCtrl = TextEditingController();
  final _picker = ImagePicker();
  PaymentMode _mode = PaymentMode.upi;
  XFile? _screenshot;
  bool _isUploading = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 80);
    if (picked != null && mounted) {
      setState(() => _screenshot = picked);
    }
  }

  Future<void> _submit() async {
    final note = _noteCtrl.text.trim();
    if (_mode != PaymentMode.cash && _screenshot == null && note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Attach a payment screenshot/receipt or enter a UPI / UTR transaction reference.',
          ),
        ),
      );
      return;
    }

    setState(() => _isUploading = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final storage = context.read<StorageService>();
      final firestore = context.read<FirestoreService>();

      String? url;
      if (_screenshot != null) {
        final storagePath = widget.isDeposit
            ? 'tenancies/${widget.tenancy!.propertyId}/deposit_${widget.tenancy!.id}_${DateTime.now().millisecondsSinceEpoch}.jpg'
            : 'tenancies/${widget.bill!.propertyId}/payment_${widget.bill!.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        url = await storage.uploadXFile(
          file: _screenshot!,
          storagePath: storagePath,
        );
      }

      if (widget.isDeposit) {
        await firestore.submitDepositPaymentProof(
          tenancy: widget.tenancy!,
          mode: _mode,
          screenshotUrl: url,
          note: note.isEmpty ? null : note,
        );
      } else {
        final effectiveAmount = widget.amountOverride ??
            (widget.isLightBillOnly
                ? widget.bill!.lightBillAmount
                : widget.bill!.balancePending);
        final formattedNote = widget.isLightBillOnly
            ? (note.isEmpty
                ? 'Light Bill Payment (${CurrencyFormatter.format(effectiveAmount)})'
                : 'Light Bill Payment (${CurrencyFormatter.format(effectiveAmount)}) • $note')
            : (note.isEmpty ? null : note);
        await firestore.submitTenantPaymentProof(
          bill: widget.bill!,
          mode: _mode,
          screenshotUrl: url,
          note: formattedNote,
        );
      }

      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              widget.isDeposit
                  ? 'Security deposit payment submitted for owner approval!'
                  : (widget.isLightBillOnly
                      ? 'Light bill payment submitted for owner approval!'
                      : 'Monthly rent payment submitted for owner approval!'),
            ),
          ),
        );
        navigator.pop();
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Submission failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDeposit = widget.isDeposit;
    final isLightBill = widget.isLightBillOnly;
    final amountPayable = isDeposit
        ? widget.tenancy!.depositBalancePending
        : (widget.amountOverride ??
            (isLightBill
                ? widget.bill!.lightBillAmount
                : widget.bill!.balancePending));
    final roomLabel =
        isDeposit ? widget.tenancy!.roomNumber : widget.bill!.roomNumber;
    final titleText = isDeposit
        ? 'Pay Security Deposit'
        : (isLightBill ? 'Pay Light Bill' : 'Pay Monthly Rent');
    final subtitleText = isDeposit
        ? 'Move-In Security Deposit • Unit $roomLabel'
        : (isLightBill
            ? '${AppDateUtils.formatBillingMonth(widget.bill!.billingMonth)} • ${widget.bill!.unitsConsumed.toStringAsFixed(0)} Units • Unit $roomLabel'
            : '${AppDateUtils.formatBillingMonth(widget.bill!.billingMonth)} • Unit $roomLabel');

    return LoadingOverlay(
      isLoading: _isUploading,
      message: 'Submitting payment details...',
      child: Scaffold(
        appBar: AppBar(title: Text(titleText)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: isDeposit
                    ? AppTheme.emeraldGradient
                    : AppTheme.heroGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subtitleText,
                    style: const TextStyle(
                      color: AppTheme.creamMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    CurrencyFormatter.format(amountPayable),
                    style: const TextStyle(
                      color: AppTheme.creamWhite,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (!isDeposit &&
                      !isLightBill &&
                      widget.bill!.lightBillStatus ==
                          LightBillStatus.awaitingReading) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Base rent payable now (electricity reading pending owner update).',
                      style: TextStyle(
                        color: AppTheme.creamHighlight,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<PaymentMode>(
              value: _mode,
              decoration: const InputDecoration(labelText: 'Payment Mode'),
              items: PaymentMode.values
                  .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _mode = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: _mode == PaymentMode.cash
                    ? 'Cash Handover Note (Optional)'
                    : 'Transaction Reference / UTR / Note',
                hintText: _mode == PaymentMode.cash
                    ? 'e.g. Paid cash directly to owner'
                    : 'e.g. GPay / PhonePe UTR #123456',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _mode == PaymentMode.cash
                  ? 'Receipt Photo (Optional for Cash)'
                  : 'Payment Screenshot / Receipt (Optional if UTR entered)',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Icon(
                      _screenshot == null
                          ? Icons.photo_library_outlined
                          : Icons.check_circle,
                    ),
                    label: Text(
                      _screenshot == null ? 'Gallery' : 'Selected',
                    ),
                    onPressed: () => _pickImage(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                    onPressed: () => _pickImage(ImageSource.camera),
                  ),
                ),
              ],
            ),
            if (_screenshot != null) ...[
              const SizedBox(height: 8),
              Text(
                'Attached: ${_screenshot!.name}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.paidGreen,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 22),
            ElevatedButton.icon(
              icon: const Icon(Icons.verified_outlined),
              onPressed: _isUploading ? null : _submit,
              label: Text(
                isDeposit
                    ? 'Submit Deposit Payment'
                    : (isLightBill
                        ? 'Submit Light Bill Payment'
                        : 'Submit Monthly Rent Payment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
