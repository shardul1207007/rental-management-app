import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/utils/validators.dart';
import '../../../backend/models/models.dart';

class VisitInquirySheet extends StatefulWidget {
  const VisitInquirySheet({
    super.key,
    required this.room,
    required this.currentUser,
  });

  final Room room;
  final User currentUser;

  @override
  State<VisitInquirySheet> createState() => _VisitInquirySheetState();
}

class _VisitInquirySheetState extends State<VisitInquirySheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _gstCtrl = TextEditingController();

  DateTime? _preferredMoveIn;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.currentUser.fullName ?? '';
    _phoneCtrl.text = widget.currentUser.phoneNumber;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _msgCtrl.dispose();
    _shopNameCtrl.dispose();
    _gstCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSending = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await context
          .read<FirestoreService>()
          .submitVisitInquiry(
            room: widget.room,
            seekerUid: widget.currentUser.id,
            seekerName: _nameCtrl.text.trim(),
            seekerPhone: _phoneCtrl.text.trim(),
            preferredMoveInDate: _preferredMoveIn,
            message: _msgCtrl.text.trim(),
            shopName: widget.room.isShop ? _shopNameCtrl.text.trim() : null,
            gstNumber: widget.room.isShop ? _gstCtrl.text.trim() : null,
          )
          .timeout(const Duration(seconds: 10));
      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Visit request sent to the owner!'),
          ),
        );
      }
    } on TimeoutException {
      if (mounted) {
        navigator.pop();
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'No internet right now — request saved offline & will send automatically once connected.',
            ),
            duration: Duration(seconds: 6),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to send inquiry: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 20, 16, bottomInset + 20),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Request Visit — ${widget.room.roomNumber} (${widget.room.category.value})',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                validator: (v) => AppValidators.validateRequired(v, 'Your Name'),
                decoration: const InputDecoration(labelText: 'Your Full Name'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                validator: AppValidators.validatePhone,
                decoration: const InputDecoration(labelText: 'Mobile Number'),
              ),
              if (widget.room.isShop) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _shopNameCtrl,
                  validator: (v) =>
                      AppValidators.validateRequired(v, 'Shop / Business Name'),
                  decoration: const InputDecoration(
                    labelText: 'Shop / Business Name *',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _gstCtrl,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 15,
                  validator: AppValidators.validateGstin,
                  decoration: const InputDecoration(
                    labelText: '15-Character GST Number (GSTIN) *',
                    hintText: '27ABCDE1234F1Z5',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  _preferredMoveIn == null
                      ? 'Preferred Move-In Date (Optional)'
                      : 'Move-In: ${AppDateUtils.formatDate(_preferredMoveIn)}',
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 3)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 180)),
                  );
                  if (picked != null) setState(() => _preferredMoveIn = picked);
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _msgCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Message / Preferred Visit Time (Optional)',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _isSending ? null : _submit,
                child: _isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.creamWhite,
                        ),
                      )
                    : const Text('Send Visit Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
