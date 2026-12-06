import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/app_constants.dart';
import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/loading_overlay.dart';
import '../../widgets/status_badge.dart';

class VacateNoticeScreen extends StatelessWidget {
  const VacateNoticeScreen({super.key, required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('1-Month Vacate Notice')),
      body: TenantVacateNoticeView(
        tenancy: tenancy,
        onSubmitted: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
      ),
    );
  }
}

class TenantVacateNoticeView extends StatefulWidget {
  const TenantVacateNoticeView({
    super.key,
    required this.tenancy,
    this.onSubmitted,
  });

  final Tenancy tenancy;
  final VoidCallback? onSubmitted;

  @override
  State<TenantVacateNoticeView> createState() => _TenantVacateNoticeViewState();
}

class _TenantVacateNoticeViewState extends State<TenantVacateNoticeView> {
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
      confirmLabel: 'Notify Owner & Submit',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<FirestoreService>().submitVacateNotice(
            tenancy: widget.tenancy,
          );
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Owner notified — 1-month vacate notice submitted!'),
          ),
        );
        widget.onSubmitted?.call();
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to submit notice: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alreadySubmitted = widget.tenancy.status == TenancyStatus.noticeGiven;
    final expectedDate = widget.tenancy.expectedVacateDate ??
        DateTime.now().add(
          const Duration(days: AppConstants.vacateNoticeDurationDays),
        );

    return LoadingOverlay(
      isLoading: _isSubmitting,
      message: 'Notifying owner & submitting notice...',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppTheme.heroGradient,
              borderRadius: BorderRadius.circular(18),
              boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppTheme.creamWhite.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.event_busy_rounded,
                    color: AppTheme.creamWhite,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1-Month Advance Vacate Notice',
                        style: TextStyle(
                          color: AppTheme.creamWhite,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Notify the owner 30 days before moving out of Unit ${widget.tenancy.roomNumber}.',
                        style: TextStyle(
                          color: AppTheme.creamHighlight.withValues(alpha: 0.9),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (alreadySubmitted)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Notice Submitted to Owner',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: 'NOTICE ACTIVE ✓',
                          color: AppTheme.noticeBlue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _infoRow(
                      'Unit',
                      '${widget.tenancy.roomNumber} (${widget.tenancy.roomCategory.value})',
                    ),
                    _infoRow(
                      'Submitted On',
                      AppDateUtils.formatDate(
                        widget.tenancy.vacateNoticeSubmittedAt,
                      ),
                    ),
                    _infoRow(
                      'Expected Vacate Date',
                      AppDateUtils.formatDate(expectedDate),
                      valueColor: AppTheme.noticeBlue,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.infoBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.infoBorder),
                      ),
                      child: const Text(
                        'The owner has been notified. On move-out day, the owner will inspect your unit and generate your deposit settlement receipt.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.infoInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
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
                    const SizedBox(height: 10),
                    _infoRow('Unit', widget.tenancy.roomNumber),
                    _infoRow(
                      'Notice Date',
                      AppDateUtils.formatDate(DateTime.now()),
                    ),
                    _infoRow(
                      'Expected Vacate Date',
                      AppDateUtils.formatDate(expectedDate),
                      valueColor: AppTheme.primaryIndigo,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Submitting this sends an instant notification to the property owner and prepares your final move-out settlement against your security deposit and move-in photos.',
                      style: TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: _isSubmitting ? null : _submitNotice,
              label: const Text('Notify Owner (Submit 1-Month Vacate Notice)'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
