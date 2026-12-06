import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/models/models.dart';
import '../../../backend/services/billing_service.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_overlay.dart';
import '../../widgets/status_badge.dart';

class RentReminderScreen extends StatefulWidget {
  const RentReminderScreen({super.key, required this.property});

  final Property property;

  @override
  State<RentReminderScreen> createState() => _RentReminderScreenState();
}

class _RentReminderScreenState extends State<RentReminderScreen> {
  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final Set<String> _selectedBillIds = <String>{};

  late int _leadDays;
  bool _hasSeededSelection = false;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _leadDays = widget.property.rentReminderDaysBeforeDue;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _selectEligibleBills(List<MonthlyBill> eligibleBills) {
    setState(() {
      _selectedBillIds
        ..clear()
        ..addAll(eligibleBills.map((b) => b.id));
    });
  }

  Future<void> _saveDefaultLeadDays(int days) async {
    final messenger = ScaffoldMessenger.of(context);
    await context.read<FirestoreService>().updatePropertyPrivacyAndRates(
          property: widget.property,
          isPublicListed: widget.property.isPublicListed,
          showOwnerPhonePublicly: widget.property.showOwnerPhonePublicly,
          residentialRate: widget.property.residentialElectricityRate,
          commercialRate: widget.property.commercialElectricityRate,
          defaultRentGraceDaysAfterDeposit:
              widget.property.defaultRentGraceDaysAfterDeposit,
          rentReminderDaysBeforeDue: days,
        );
    if (mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved default reminder window to $days day(s) before due date.',
          ),
        ),
      );
    }
  }

  Future<void> _sendReminders(List<MonthlyBill> selectedBills) async {
    if (selectedBills.isEmpty) return;

    setState(() => _isSending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sentCount =
          await context.read<FirestoreService>().sendRentPaymentReminders(
                bills: selectedBills,
                customTitle: _titleCtrl.text,
                customNote: _noteCtrl.text,
              );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Rent payment reminder sent to $sentCount tenant(s)!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to send reminders: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return LoadingOverlay(
      isLoading: _isSending,
      message: 'Sending rent reminders to tenants...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Notify Tenants to Pay Rent')),
        body: StreamBuilder<List<MonthlyBill>>(
          stream: firestore.watchPropertyBills(
            propertyId: widget.property.id,
            ownerId: widget.property.ownerId,
          ),
          builder: (context, billsSnap) {
            if (billsSnap.connectionState == ConnectionState.waiting &&
                !billsSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final allOpenBills = (billsSnap.data ?? const [])
                .where(
                  (b) =>
                      !b.isPaid &&
                      b.status != BillStatus.pendingApproval &&
                      b.balancePending > 0.01,
                )
                .toList()
              ..sort((a, b) => a.effectiveDueDate.compareTo(b.effectiveDueDate));

            // Keep earliest open unpaid bill per tenancy to avoid duplicates
            final latestBillByTenancy = <String, MonthlyBill>{};
            for (final b in allOpenBills) {
              latestBillByTenancy.putIfAbsent(b.tenancyId, () => b);
            }
            final openBills = latestBillByTenancy.values.toList()
              ..sort((a, b) => a.effectiveDueDate.compareTo(b.effectiveDueDate));

            final eligibleBills = openBills
                .where(
                  (b) => BillingService.isBillEligibleForReminder(
                    b,
                    daysBeforeDue: _leadDays,
                  ),
                )
                .toList();
            final upcomingLaterBills = openBills
                .where(
                  (b) => !BillingService.isBillEligibleForReminder(
                    b,
                    daysBeforeDue: _leadDays,
                  ),
                )
                .toList();

            if (!_hasSeededSelection && openBills.isNotEmpty) {
              _hasSeededSelection = true;
              _selectedBillIds.addAll(eligibleBills.map((b) => b.id));
            }

            final selectedBills = openBills
                .where((b) => _selectedBillIds.contains(b.id))
                .toList();

            return StreamBuilder<List<IssueNotice>>(
              stream: firestore.watchPropertyIssues(
                widget.property.id,
                ownerId: widget.property.ownerId,
              ),
              builder: (context, issuesSnap) {
                final pastReminders = (issuesSnap.data ?? const [])
                    .where((i) => i.type == IssueNoticeType.rentReminder)
                    .toList();

                final lastReminderByKey = <String, DateTime>{};
                for (final r in pastReminders) {
                  if (r.tenancyId == null) continue;
                  final key = '${r.tenancyId}|${r.billingMonth}';
                  lastReminderByKey.putIfAbsent(key, () => r.createdAt);
                }

                return Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: AppTheme.heroGradient,
                              borderRadius: BorderRadius.circular(18),
                              boxShadow:
                                  AppTheme.softShadow(AppTheme.primaryIndigo),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.notifications_active_rounded,
                                      color: AppTheme.creamHighlight,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Rent Due Reminders',
                                        style: TextStyle(
                                          color: AppTheme.creamWhite,
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Send a payment notification to tenants due within $_leadDays day(s) or already overdue. Tenants see the alert on their Home & Rent screen and receive a push notification.',
                                  style: TextStyle(
                                    color: AppTheme.creamHighlight.withValues(
                                      alpha: 0.92,
                                    ),
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Notify Before Due Date',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final days in const [3, 5, 7, 10])
                                ChoiceChip(
                                  label: Text(
                                    days == 5
                                        ? '$days Days (Default)'
                                        : '$days Days Before',
                                  ),
                                  selected: _leadDays == days,
                                  onSelected: (_) {
                                    setState(() {
                                      _leadDays = days;
                                    });
                                    final nextEligible = openBills
                                        .where(
                                          (b) => BillingService
                                              .isBillEligibleForReminder(
                                            b,
                                            daysBeforeDue: days,
                                          ),
                                        )
                                        .toList();
                                    _selectEligibleBills(nextEligible);
                                  },
                                ),
                            ],
                          ),
                          if (_leadDays !=
                              widget.property.rentReminderDaysBeforeDue) ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () =>
                                    _saveDefaultLeadDays(_leadDays),
                                icon: const Icon(Icons.bookmark_added_outlined,
                                    size: 16),
                                label: Text(
                                  'Save $_leadDays Days as Property Default',
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          TextField(
                            controller: _titleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Custom Title (Optional)',
                              hintText: 'Leave blank for smart due-date title',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _noteCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Additional Owner Note (Optional)',
                              hintText:
                                  'e.g. Please upload UPI screenshot after paying',
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (openBills.isEmpty)
                            const EmptyStateWidget(
                              icon: Icons.check_circle_outline_rounded,
                              title: 'No Pending Rent Bills',
                              subtitle:
                                  'All tenants have either paid or submitted payment proofs for verification.',
                            )
                          else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Within $_leadDays Days or Overdue (${eligibleBills.length})',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (eligibleBills.isNotEmpty)
                                  TextButton(
                                    onPressed: () {
                                      final allSelected = eligibleBills.every(
                                        (b) => _selectedBillIds.contains(b.id),
                                      );
                                      setState(() {
                                        if (allSelected) {
                                          for (final b in eligibleBills) {
                                            _selectedBillIds.remove(b.id);
                                          }
                                        } else {
                                          for (final b in eligibleBills) {
                                            _selectedBillIds.add(b.id);
                                          }
                                        }
                                      });
                                    },
                                    child: Text(
                                      eligibleBills.every(
                                        (b) => _selectedBillIds.contains(b.id),
                                      )
                                          ? 'Clear'
                                          : 'Select All',
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (eligibleBills.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppTheme.creamSubtle
                                      .withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(14),
                                  border:
                                      Border.all(color: AppTheme.borderLight),
                                ),
                                child: Text(
                                  'No unpaid tenants are within $_leadDays day(s) of due date right now. You can still select tenants with later due dates below.',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              )
                            else
                              for (final bill in eligibleBills)
                                _ReminderBillTile(
                                  bill: bill,
                                  selected: _selectedBillIds.contains(bill.id),
                                  lastRemindedAt: lastReminderByKey[
                                      '${bill.tenancyId}|${bill.billingMonth}'],
                                  onChanged: (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedBillIds.add(bill.id);
                                      } else {
                                        _selectedBillIds.remove(bill.id);
                                      }
                                    });
                                  },
                                ),
                            if (upcomingLaterBills.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                'Later Due Dates (> $_leadDays Days Left • ${upcomingLaterBills.length})',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              for (final bill in upcomingLaterBills)
                                _ReminderBillTile(
                                  bill: bill,
                                  selected: _selectedBillIds.contains(bill.id),
                                  lastRemindedAt: lastReminderByKey[
                                      '${bill.tenancyId}|${bill.billingMonth}'],
                                  onChanged: (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedBillIds.add(bill.id);
                                      } else {
                                        _selectedBillIds.remove(bill.id);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                        decoration: const BoxDecoration(
                          color: AppTheme.creamSurface,
                          border: Border(
                            top: BorderSide(color: AppTheme.borderLight),
                          ),
                        ),
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.notifications_active_rounded),
                          label: Text(
                            selectedBills.isEmpty
                                ? 'Select Tenant(s) to Notify'
                                : 'Notify Selected Tenants (${selectedBills.length})',
                          ),
                          onPressed: _isSending || selectedBills.isEmpty
                              ? null
                              : () => _sendReminders(selectedBills),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ReminderBillTile extends StatelessWidget {
  const _ReminderBillTile({
    required this.bill,
    required this.selected,
    required this.lastRemindedAt,
    required this.onChanged,
  });

  final MonthlyBill bill;
  final bool selected;
  final DateTime? lastRemindedAt;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final overdue = bill.overdueDays();
    final daysLeft = bill.daysUntilDue();
    final badgeText = overdue > 0
        ? 'OVERDUE ${overdue}D'
        : (daysLeft == 0 ? 'DUE TODAY' : 'DUE IN ${daysLeft}D');
    final badgeColor = overdue > 0
        ? AppTheme.overdueRed
        : (daysLeft <= 2 ? AppTheme.pendingYellow : AppTheme.primaryIndigo);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: CheckboxListTile(
        value: selected,
        onChanged: onChanged,
        controlAffinity: ListTileControlAffinity.leading,
        title: Row(
          children: [
            Expanded(
              child: Text(
                '${bill.roomNumber} • ${bill.tenantName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
            const SizedBox(width: 6),
            StatusBadge(label: badgeText, color: badgeColor),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pending: ${CurrencyFormatter.format(bill.balancePending)} • Due: ${AppDateUtils.formatDate(bill.effectiveDueDate)}',
                style: const TextStyle(fontSize: 12.5),
              ),
              if (lastRemindedAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Last notified: ${AppDateUtils.formatDateTime(lastRemindedAt)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.paidGreen,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
