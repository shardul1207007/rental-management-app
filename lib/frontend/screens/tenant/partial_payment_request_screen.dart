import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/utils/validators.dart';
import '../../../backend/models/models.dart';
import '../../widgets/loading_overlay.dart';

class PartialPaymentRequestScreen extends StatefulWidget {
  const PartialPaymentRequestScreen({super.key, required this.bill});

  final MonthlyBill bill;

  @override
  State<PartialPaymentRequestScreen> createState() =>
      _PartialPaymentRequestScreenState();
}

class _PartialPaymentRequestScreenState
    extends State<PartialPaymentRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  ExtensionOption _selectedOption = ExtensionOption.plus5Days;
  bool _isBusy = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final partial = double.parse(_amountCtrl.text.trim());
    if (partial >= widget.bill.totalPayable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Partial amount must be less than total payable bill.'),
        ),
      );
      return;
    }

    setState(() => _isBusy = true);
    try {
      await context.read<FirestoreService>().submitPartialPaymentRequest(
            bill: widget.bill,
            proposedPartialAmount: partial,
            requestedOption: _selectedOption,
            reason: _reasonCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Partial payment request sent to owner!'),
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
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final daysLeft = AppDateUtils.daysUntilDue(widget.bill.dueDate);

    return LoadingOverlay(
      isLoading: _isBusy,
      message: 'Sending request to owner...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Advance Partial-Payment Request')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: AppTheme.infoBg,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Total Bill: ${CurrencyFormatter.format(widget.bill.totalPayable)}\nDue Date: ${AppDateUtils.formatDate(widget.bill.dueDate)} ($daysLeft days remaining — eligible under 5–10 day advance policy).',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                validator: (v) => AppValidators.validatePositiveNumber(
                  v,
                  field: 'Partial Amount',
                ),
                decoration: const InputDecoration(
                  labelText: 'Partial Amount You Will Pay on Due Date (₹)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ExtensionOption>(
                value: _selectedOption,
                decoration: const InputDecoration(
                  labelText: 'Balance Extension Plan',
                ),
                items: ExtensionOption.values
                    .map((o) => DropdownMenuItem(value: o, child: Text(o.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedOption = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonCtrl,
                maxLines: 3,
                validator: (v) =>
                    AppValidators.validateRequired(v, 'Reason for extension'),
                decoration: const InputDecoration(
                  labelText: 'Reason / Explanation',
                ),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: _isBusy ? null : _submit,
                child: const Text('Submit Request for Owner Approval'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
