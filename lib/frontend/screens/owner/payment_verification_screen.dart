import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';
import '../../widgets/network_image_viewer.dart';

class PaymentVerificationScreen extends StatefulWidget {
  const PaymentVerificationScreen({super.key, required MonthlyBill this.bill})
      : tenancy = null;

  const PaymentVerificationScreen.deposit({
    super.key,
    required Tenancy this.tenancy,
  }) : bill = null;

  final MonthlyBill? bill;
  final Tenancy? tenancy;

  bool get isDeposit => tenancy != null;

  @override
  State<PaymentVerificationScreen> createState() =>
      _PaymentVerificationScreenState();
}

class _PaymentVerificationScreenState extends State<PaymentVerificationScreen> {
  final _amountCtrl = TextEditingController();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    final defaultAmt = widget.isDeposit
        ? widget.tenancy!.depositBalancePending
        : widget.bill!.balancePending;
    _amountCtrl.text = defaultAmt.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid received amount')),
      );
      return;
    }

    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final firestore = context.read<FirestoreService>();
      if (widget.isDeposit) {
        await firestore.verifyDepositPayment(
          tenancy: widget.tenancy!,
          approve: true,
          approvedAmount: amount,
        );
      } else {
        await firestore.verifyTenantPayment(
          bill: widget.bill!,
          approve: true,
          approvedAmount: amount,
        );
      }
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              widget.isDeposit
                  ? 'Security deposit approved and marked paid!'
                  : 'Monthly rent payment approved and marked paid!',
            ),
          ),
        );
        navigator.pop();
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _reject() async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Payment Proof'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Rejection Reason',
            hintText: 'e.g. Blurry screenshot / amount mismatch',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.overdueRed,
            ),
            onPressed: () => Navigator.of(ctx).pop(reasonCtrl.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final firestore = context.read<FirestoreService>();
      if (widget.isDeposit) {
        await firestore.verifyDepositPayment(
          tenancy: widget.tenancy!,
          approve: false,
          rejectionReason:
              reason.isEmpty ? 'Deposit payment proof rejected' : reason,
        );
      } else {
        await firestore.verifyTenantPayment(
          bill: widget.bill!,
          approve: false,
          rejectionReason: reason.isEmpty ? 'Payment proof rejected' : reason,
        );
      }
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Payment proof rejected.')),
        );
        navigator.pop();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDeposit = widget.isDeposit;
    final roomNumber =
        isDeposit ? widget.tenancy!.roomNumber : widget.bill!.roomNumber;
    final tenantName =
        isDeposit ? widget.tenancy!.tenantName : widget.bill!.tenantName;
    final totalAmount = isDeposit
        ? widget.tenancy!.agreedSecurityDeposit
        : widget.bill!.totalPayable;
    final modeLabel = isDeposit
        ? (widget.tenancy!.depositPaymentMode?.label ?? '-')
        : (widget.bill!.paymentMode?.label ?? '-');
    final note = isDeposit
        ? widget.tenancy!.depositPaymentNote
        : widget.bill!.paymentNote;
    final screenshotUrl = isDeposit
        ? widget.tenancy!.depositPaymentScreenshotUrl
        : widget.bill!.paymentScreenshotUrl;

    return LoadingOverlay(
      isLoading: _isBusy,
      message: 'Updating verification status...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            isDeposit
                ? 'Verify Deposit — $roomNumber'
                : 'Verify Rent — $roomNumber',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tenantName,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isDeposit
                          ? 'Payment Type: Move-In Security Deposit'
                          : 'Month: ${AppDateUtils.formatBillingMonth(widget.bill!.billingMonth)}',
                    ),
                    Text(
                      'Expected Amount: ${CurrencyFormatter.format(totalAmount)}',
                    ),
                    Text(
                      'Payment Mode: $modeLabel',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (note != null && note.isNotEmpty)
                      Text('Tenant Note: $note'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (screenshotUrl != null) ...[
              const Text(
                'Uploaded Payment Screenshot (Tap to zoom)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Center(
                child: NetworkImageThumbnail(
                  imageUrl: screenshotUrl,
                  width: double.infinity,
                  height: 260,
                  caption: 'Payment Proof - $roomNumber',
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Verified Amount Received (₹)',
                helperText: 'Confirm exact amount received from tenant',
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.overdueRed,
                      side: const BorderSide(color: AppTheme.overdueRed),
                    ),
                    icon: const Icon(Icons.close),
                    label: const Text('Reject'),
                    onPressed: _isBusy ? null : _reject,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.paidGreen,
                    ),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Approve & Mark Paid'),
                    onPressed: _isBusy ? null : _approve,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
