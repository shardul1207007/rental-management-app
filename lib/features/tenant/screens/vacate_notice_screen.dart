import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/confirm_dialog.dart';
import '../../../widgets/loading_overlay.dart';

class VacateNoticeScreen extends StatefulWidget {
  const VacateNoticeScreen({super.key, required this.tenancy});

  final Tenancy tenancy;

  @override
  State<VacateNoticeScreen> createState() => _VacateNoticeScreenState();
}

class _VacateNoticeScreenState extends State<VacateNoticeScreen> {
  bool _isSubmitting = false;

  Future<void> _submitNotice() async {
    final vacateDate = DateTime.now().add(
      const Duration(days: AppConstants.vacateNoticeDurationDays),
    );
    final confirmed = await showConfirmDialog(
      context,
      title: 'Confirm 1-Month Vacate Notice',
      message:
          'Your expected vacate date will be set to ${AppDateUtils.formatDate(vacateDate)}. Your unit will be listed as available from that date and the owner will be notified.',
      confirmLabel: 'Submit Notice',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await context.read<FirestoreService>().submitVacateNotice(
            tenancy: widget.tenancy,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('1-month vacate notice submitted!')),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expectedDate = DateTime.now().add(
      const Duration(days: AppConstants.vacateNoticeDurationDays),
    );

    return LoadingOverlay(
      isLoading: _isSubmitting,
      message: 'Submitting vacate notice...',
      child: Scaffold(
        appBar: AppBar(title: const Text('1-Month Vacate Notice')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '30-Day Standard Notice Policy',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Unit: ${widget.tenancy.roomNumber}'),
                      Text(
                        'Notice Date: ${AppDateUtils.formatDate(DateTime.now())}',
                      ),
                      Text(
                        'Expected Vacate Date: ${AppDateUtils.formatDate(expectedDate)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryIndigo,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Once submitted, the owner will finalize your deposit settlement on move-out after inspecting the room against your move-in photos.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submitNotice,
                child: const Text('Submit 1-Month Vacate Notice'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
