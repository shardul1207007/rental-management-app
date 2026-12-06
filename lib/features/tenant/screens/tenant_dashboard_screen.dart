import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/billing_service.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/broadcast_banner.dart';
import '../../../widgets/language_selector.dart';
import '../../../widgets/status_badge.dart';
import '../../auth/providers/auth_provider.dart';
import '../../discovery/screens/vacancy_finder_screen.dart';
import 'partial_payment_request_screen.dart';
import 'raise_issue_screen.dart';
import 'submit_payment_screen.dart';
import 'tenant_documents_screen.dart';
import 'vacate_notice_screen.dart';

class TenantDashboardScreen extends StatelessWidget {
  const TenantDashboardScreen({
    super.key,
    required this.user,
    required this.tenancy,
  });

  static final Set<String> _ensuredMonthKeys = <String>{};

  final User user;
  final Tenancy tenancy;

  MonthlyBill _buildDraftRentBill(Tenancy tenancy, Property? property) {
    final now = DateTime.now();
    final monthKey = AppDateUtils.billingMonthKey(now);
    return MonthlyBill(
      id: '${tenancy.id}_$monthKey',
      propertyId: tenancy.propertyId,
      roomId: tenancy.roomId,
      roomNumber: tenancy.roomNumber,
      roomCategory: tenancy.roomCategory,
      tenancyId: tenancy.id,
      ownerId: tenancy.ownerId,
      tenantUid: tenancy.tenantUid ?? user.id,
      tenantName: tenancy.tenantName,
      tenantPhone: tenancy.tenantPhone,
      billingMonth: monthKey,
      baseRent: tenancy.agreedMonthlyRent,
      meterPrevReading: tenancy.openingMeterReading,
      meterCurrReading: tenancy.openingMeterReading,
      electricityRatePerUnit:
          property?.rateForCategory(tenancy.roomCategory) ?? 9.0,
      lightBillStatus: LightBillStatus.awaitingReading,
      totalPayable: tenancy.agreedMonthlyRent,
      balancePending: tenancy.agreedMonthlyRent,
      dueDate: tenancy.dueDateForBillingMonth(now.year, now.month),
      status: BillStatus.awaitingReading,
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tr('tenant_dashboard'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              'Unit ${tenancy.roomNumber} • ${tenancy.roomCategory.value}',
              style: const TextStyle(fontSize: 12, color: AppTheme.creamMuted),
            ),
          ],
        ),
        actions: [
          const LanguageSelectorButton(),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'finder') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => VacancyFinderScreen(
                      currentUser: user,
                      isEmbeddedBrowse: true,
                    ),
                  ),
                );
              } else if (v == 'logout') {
                await context.read<AuthStateProvider>().signOut();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'finder',
                child: Text(l10n.publicFinder),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Text(l10n.logout),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<Property?>(
        stream: firestore.watchProperty(tenancy.propertyId),
        builder: (context, propSnap) {
          final property = propSnap.data;

          return StreamBuilder<List<MonthlyBill>>(
            stream: firestore.watchTenancyBills(
              tenancy.id,
              tenantUid: user.id,
            ),
            builder: (context, billsSnap) {
              final bills = billsSnap.data ?? const [];
              final currentBill = BillingService.selectActiveBillForTenancy(
                tenancy,
                bills,
              );
              final rentUnlocked = tenancy.hasFirstRentUnlocked();

              if (currentBill == null && rentUnlocked) {
                final monthKey = AppDateUtils.billingMonthKey(DateTime.now());
                final ensureKey = '${tenancy.id}|$monthKey';
                if (_ensuredMonthKeys.add(ensureKey)) {
                  Future.microtask(() async {
                    try {
                      await firestore.ensureCurrentMonthBillForTenancy(
                        property: property,
                        tenancy: tenancy,
                      );
                    } catch (_) {
                      _ensuredMonthKeys.remove(ensureKey);
                    }
                  });
                }
              }

              final effectiveBill = currentBill ??
                  (rentUnlocked ? _buildDraftRentBill(tenancy, property) : null);
              final showRentBillCard = effectiveBill != null;

              return StreamBuilder<List<PartialRequest>>(
                stream: firestore.watchTenantPartialRequests(
                  tenancy.id,
                  tenantUid: user.id,
                ),
                builder: (context, partialSnap) {
                  final partialRequests = partialSnap.data ?? const [];

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (property != null && property.hasActiveBroadcast) ...[
                        BroadcastAlertBanner(
                          title:
                              property.activeBroadcastTitle ?? 'Owner Notice',
                          message: property.activeBroadcastMessage!,
                          sentAt: property.activeBroadcastAt,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (tenancy.status == TenancyStatus.noticeGiven &&
                          tenancy.expectedVacateDate != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.infoBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.infoBorder),
                          ),
                          child: Text(
                            '1-Month Vacate Notice Active — Expected Vacate Date: ${AppDateUtils.formatDate(tenancy.expectedVacateDate)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.infoInk,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _PaymentJourneyBanner(
                        tenancy: tenancy,
                        rentUnlocked: rentUnlocked || showRentBillCard,
                        currentCyclePaid: effectiveBill?.isPaid ?? false,
                        currentBill: effectiveBill,
                      ),
                      const SizedBox(height: 14),
                      if (tenancy.agreedSecurityDeposit > 0) ...[
                        _TenantDepositCard(tenancy: tenancy),
                        const SizedBox(height: 14),
                      ],
                      if (showRentBillCard)
                        _TenantBillCard(
                          bill: effectiveBill,
                          tenancy: tenancy,
                          l10n: l10n,
                        )
                      else
                        _UpcomingFirstRentCard(tenancy: tenancy),
                      if (partialRequests.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _LatestPartialRequestStatusCard(
                          request: partialRequests.first,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _TenantQuickMenuGrid(
                        tenancy: tenancy,
                        property: property,
                        bills: bills,
                        l10n: l10n,
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _TenantBillCard extends StatelessWidget {
  const _TenantBillCard({
    required this.bill,
    required this.tenancy,
    required this.l10n,
  });

  final MonthlyBill bill;
  final Tenancy tenancy;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final overdueDays = bill.overdueDays();
    final daysLeft = bill.daysUntilDue();
    final canPartial = bill.canRequestPartialExtension();
    final anchor = tenancy.depositPaidAnchorDate ?? tenancy.agreementStartDate;
    final isDepositCycle =
        bill.billingMonth == AppDateUtils.billingMonthKey(anchor);
    final isPendingVerification = bill.status == BillStatus.pendingApproval;

    final badgeLabel = bill.isPaid
        ? 'PAID'
        : isPendingVerification
            ? 'VERIFYING'
            : overdueDays > 0
                ? 'OVERDUE (${overdueDays}D)'
                : isDepositCycle
                    ? (daysLeft > 0 ? 'DUE IN ${daysLeft}D' : 'DUE TODAY')
                    : (daysLeft == 0 ? 'DUE TODAY' : 'DUE');

    final badgeColor = bill.isPaid
        ? AppTheme.paidGreen
        : isPendingVerification
            ? AppTheme.pendingYellow
            : (overdueDays > 0 ? AppTheme.overdueRed : AppTheme.primaryIndigo);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Rent + Light Bill (${AppDateUtils.formatBillingMonth(bill.billingMonth)})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                StatusBadge(
                  label: badgeLabel,
                  color: badgeColor,
                ),
              ],
            ),
            if (overdueDays > 0) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppTheme.dangerBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.overdueRed),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Overdue by $overdueDays Day(s)',
                      style: const TextStyle(
                        color: AppTheme.dangerInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDepositCycle
                          ? 'Your ${tenancy.firstRentGraceDays}-day window after deposit ended on ${AppDateUtils.formatDate(bill.effectiveDueDate)}.'
                          : 'Due date was ${AppDateUtils.formatDate(bill.effectiveDueDate)}. Please pay immediately.',
                      style: const TextStyle(
                        color: AppTheme.dangerInk,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (!bill.isPaid && !isPendingVerification) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: daysLeft <= 1 ? AppTheme.warningBg : AppTheme.infoBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: daysLeft <= 1
                        ? AppTheme.warningBorder
                        : AppTheme.infoBorder,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 18,
                      color: daysLeft <= 1
                          ? AppTheme.warningInk
                          : AppTheme.primaryIndigo,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isDepositCycle
                                ? (daysLeft > 0
                                    ? 'Pay Rent Within ${tenancy.firstRentGraceDays} Days • $daysLeft Day(s) Left'
                                    : 'Final Day (${AppDateUtils.formatDate(bill.effectiveDueDate)}) — Overdue Tomorrow')
                                : (daysLeft > 0
                                    ? 'Rent Due in $daysLeft Day(s) (by ${AppDateUtils.formatDate(bill.effectiveDueDate)})'
                                    : 'Rent Due Today (${AppDateUtils.formatDate(bill.effectiveDueDate)})'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: daysLeft <= 1
                                  ? AppTheme.warningInk
                                  : AppTheme.infoInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isDepositCycle
                                ? 'Deposit ${tenancy.isDepositPaid ? "Paid" : "Submitted"} ✓ — Overdue notice starts after ${AppDateUtils.formatDate(bill.effectiveDueDate)} (${tenancy.firstRentGraceDays}-day limit).'
                                : 'Overdue notice starts after ${AppDateUtils.formatDate(bill.effectiveDueDate)}.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: daysLeft <= 1
                                  ? AppTheme.warningInk
                                  : AppTheme.infoInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (bill.status == BillStatus.rejected &&
                bill.rejectionReason != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  'Payment Rejected: ${bill.rejectionReason}',
                  style: const TextStyle(
                    color: AppTheme.warningInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.creamSubtle.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                children: [
                  _line(l10n.tr('base_rent'), CurrencyFormatter.format(bill.baseRent)),
                  if (bill.carryForwardAmount > 0)
                    _line(
                      'Carry Forward Balance',
                      CurrencyFormatter.format(bill.carryForwardAmount),
                    ),
                  _line(
                    '${l10n.tr('light_bill')} (${bill.meterPrevReading.toStringAsFixed(0)} → ${bill.meterCurrReading.toStringAsFixed(0)} = ${bill.unitsConsumed.toStringAsFixed(0)} units)',
                    bill.lightBillStatus == LightBillStatus.awaitingReading
                        ? 'Awaiting Owner Reading'
                        : CurrencyFormatter.format(bill.lightBillAmount),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bill.balancePending > 0
                    ? AppTheme.dangerBg
                    : AppTheme.successBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: bill.balancePending > 0
                      ? AppTheme.dangerBorder
                      : AppTheme.successBorder,
                ),
              ),
              child: Column(
                children: [
                  _line(
                    l10n.tr('total_payable'),
                    CurrencyFormatter.format(bill.totalPayable),
                    bold: true,
                  ),
                  if (bill.amountPaid > 0)
                    _line('Paid So Far', CurrencyFormatter.format(bill.amountPaid)),
                  const Divider(height: 14),
                  _line(
                    'Balance Pending',
                    CurrencyFormatter.format(bill.balancePending),
                    bold: true,
                    valColor: bill.balancePending > 0
                        ? AppTheme.overdueRed
                        : AppTheme.paidGreen,
                  ),
                  const SizedBox(height: 2),
                  _line(
                    bill.extendedDueDate != null
                        ? 'Extended Due Date'
                        : l10n.tr('due_date'),
                    AppDateUtils.formatDate(bill.effectiveDueDate),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (bill.lightBillStatus == LightBillStatus.awaitingReading &&
                !bill.isPaid &&
                bill.status != BillStatus.pendingApproval) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.infoBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.infoBorder),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.electric_meter_outlined,
                      size: 18,
                      color: AppTheme.primaryBright,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Electricity meter reading is pending owner update. You can pay your Base Rent now.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.infoInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!bill.isPaid &&
                bill.status != BillStatus.pendingApproval &&
                bill.balancePending > 0.01)
              ElevatedButton.icon(
                style: overdueDays > 0
                    ? ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.overdueRed,
                      )
                    : null,
                icon: const Icon(Icons.payment_rounded),
                label: Text(
                  bill.lightBillStatus == LightBillStatus.ready
                      ? (overdueDays > 0
                          ? 'Pay Overdue Rent + Light (${CurrencyFormatter.format(bill.balancePending)})'
                          : 'Pay Rent + Light Bill (${CurrencyFormatter.format(bill.balancePending)})')
                      : (overdueDays > 0
                          ? 'Pay Overdue Rent (${CurrencyFormatter.format(bill.balancePending)})'
                          : 'Pay Rent (${CurrencyFormatter.format(bill.balancePending)})'),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SubmitPaymentScreen(bill: bill),
                  ),
                ),
              )
            else if (bill.status == BillStatus.pendingApproval)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.hourglass_top_rounded,
                        size: 18, color: AppTheme.pendingYellow),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Rent Payment Under Owner Verification',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.warningInk,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (bill.isPaid) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.successBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.successBorder),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_rounded,
                        size: 18, color: AppTheme.paidGreen),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Monthly Rent Paid & Verified',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.successInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.infoBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.infoBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_repeat_rounded,
                      size: 17,
                      color: AppTheme.primaryIndigo,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Monthly rent for ${AppDateUtils.formatBillingMonth(bill.billingMonth)} is settled. Next month\'s rent follows your due day (${tenancy.rentDueDay}th).',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.infoInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!bill.isPaid && tenancy.isDepositSubmitted) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.infoBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.infoBorder),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 17,
                      color: AppTheme.primaryIndigo,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Your deposit payment proof is under owner verification. You can pay monthly rent below right now.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.infoInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!bill.isPaid) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.schedule_send_outlined),
                label: Text(
                  canPartial
                      ? l10n.requestPartialPayment
                      : 'Advance Partial Payment (Available >= 5 days before due date)',
                ),
                onPressed: canPartial
                    ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PartialPaymentRequestScreen(bill: bill),
                          ),
                        )
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _line(String k, String v, {bool bold = false, Color? valColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(k, style: const TextStyle(color: AppTheme.textMuted)),
          ),
          const SizedBox(width: 8),
          Text(
            v,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 16 : 13.5,
              color: valColor ?? AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentJourneyBanner extends StatelessWidget {
  const _PaymentJourneyBanner({
    required this.tenancy,
    required this.rentUnlocked,
    required this.currentCyclePaid,
    this.currentBill,
  });

  final Tenancy tenancy;
  final bool rentUnlocked;
  final bool currentCyclePaid;
  final MonthlyBill? currentBill;

  @override
  Widget build(BuildContext context) {
    final depositDone = tenancy.isDepositSubmittedOrPaid;
    final overdueDays = currentBill?.overdueDays() ?? 0;
    final dueDate = currentBill?.effectiveDueDate ?? tenancy.firstRentDueDate;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'How Your Payments Work',
            style: TextStyle(
              color: AppTheme.creamWhite,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StepPill(
                  step: '1. At Entry',
                  label: 'Security Deposit',
                  statusText: tenancy.isDepositPaid
                      ? 'Paid ✓'
                      : (tenancy.isDepositSubmitted
                          ? 'Submitted ✓'
                          : 'Pay First'),
                  active: !depositDone,
                  done: depositDone,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: AppTheme.creamHighlight.withValues(alpha: 0.75),
                  size: 16,
                ),
              ),
              Expanded(
                child: _StepPill(
                  step: '2. Within ${tenancy.firstRentGraceDays} Days',
                  label: 'Monthly Rent + Light',
                  statusText: currentCyclePaid
                      ? 'Paid ✓'
                      : (rentUnlocked
                          ? (overdueDays > 0
                              ? 'Overdue ${overdueDays}d'
                              : 'Pay by ${AppDateUtils.formatDate(dueDate)}')
                          : 'After Deposit'),
                  active: rentUnlocked && !currentCyclePaid,
                  done: currentCyclePaid,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.step,
    required this.label,
    required this.statusText,
    required this.active,
    required this.done,
  });

  final String step;
  final String label;
  final String statusText;
  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = done
        ? const Color(0xFF6EE7B7)
        : (active ? AppTheme.creamHighlight : AppTheme.creamMuted);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.creamWhite.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? color.withValues(alpha: 0.75)
              : AppTheme.creamHighlight.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            step,
            style: const TextStyle(
              color: AppTheme.creamMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.creamWhite,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            statusText,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingFirstRentCard extends StatelessWidget {
  const _UpcomingFirstRentCard({required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    final currentMonthLabel =
        AppDateUtils.formatBillingMonth(AppDateUtils.billingMonthKey(DateTime.now()));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Step 2: Monthly Rent ($currentMonthLabel)',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                StatusBadge(
                  label: 'Within ${tenancy.firstRentGraceDays}d After Deposit',
                  color: AppTheme.primaryIndigo,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.creamSubtle.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Text(
                'First complete Step 1 (Security Deposit). Right after your deposit is paid and verified, your payment option for $currentMonthLabel rent (${CurrencyFormatter.format(tenancy.agreedMonthlyRent)}) + Light Bill unlocks with a ${tenancy.firstRentGraceDays}-day payment window.',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textMuted,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TenantDepositCard extends StatelessWidget {
  const _TenantDepositCard({required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    final isPaid = tenancy.isDepositPaid;
    final isPending =
        tenancy.depositStatus == DepositPaymentStatus.pendingApproval;
    final isRejected = tenancy.depositStatus == DepositPaymentStatus.rejected;

    if (isPaid) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.successBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.successBorder),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: AppTheme.paidGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Move-In Security Deposit',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '${CurrencyFormatter.format(tenancy.agreedSecurityDeposit)} verified & held',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.paidGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const StatusBadge(label: 'PAID', color: AppTheme.paidGreen),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: isPending
                  ? AppTheme.pendingYellow
                  : AppTheme.secondaryTeal,
              width: 5,
            ),
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Move-In Security Deposit',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                StatusBadge(
                  label: tenancy.depositStatus.label.toUpperCase(),
                  color: isPending
                      ? AppTheme.pendingYellow
                      : (isRejected
                          ? AppTheme.overdueRed
                          : AppTheme.secondaryTeal),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Deposit Due: ${CurrencyFormatter.format(tenancy.depositBalancePending)}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.secondaryTeal,
              ),
            ),
            if (isRejected && tenancy.depositRejectionReason != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: Text(
                  'Rejected: ${tenancy.depositRejectionReason}',
                  style: const TextStyle(
                    color: AppTheme.warningInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (isPending)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.warningBorder),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.hourglass_top_rounded,
                        size: 18, color: AppTheme.pendingYellow),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Deposit Paid — Under Owner Verification (Pay Rent unlocked below)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.warningInk,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.secondaryTeal,
                ),
                icon: const Icon(Icons.shield_outlined),
                label: Text(
                  'Pay Security Deposit (${CurrencyFormatter.format(tenancy.depositBalancePending)})',
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        SubmitPaymentScreen.deposit(tenancy: tenancy),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LatestPartialRequestStatusCard extends StatelessWidget {
  const _LatestPartialRequestStatusCard({required this.request});

  final PartialRequest request;

  @override
  Widget build(BuildContext context) {
    final (accent, icon) = switch (request.status) {
      PartialRequestStatus.approved ||
      PartialRequestStatus.modifiedApproved =>
        (
          AppTheme.paidGreen,
          Icons.check_circle_rounded,
        ),
      PartialRequestStatus.declined => (
          AppTheme.overdueRed,
          Icons.cancel_rounded,
        ),
      PartialRequestStatus.pending => (
          AppTheme.pendingYellow,
          Icons.schedule_rounded,
        ),
    };
    return Card(
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accent, width: 4)),
        ),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          title: Text(
            'Partial Extension (${AppDateUtils.formatBillingMonth(request.billingMonth)}): ${request.status.value.toUpperCase()}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          subtitle: Text(
            request.approvedExtendedDueDate != null
                ? 'Extended Due Date: ${AppDateUtils.formatDate(request.approvedExtendedDueDate)}'
                : 'Plan: ${request.requestedExtensionOption.label}',
          ),
        ),
      ),
    );
  }
}

class _TenantQuickMenuGrid extends StatelessWidget {
  const _TenantQuickMenuGrid({
    required this.tenancy,
    required this.property,
    required this.bills,
    required this.l10n,
  });

  final Tenancy tenancy;
  final Property? property;
  final List<MonthlyBill> bills;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tenant Services',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        _TenantServiceTile(
          icon: Icons.build_circle_outlined,
          accentColor: AppTheme.pendingYellow,
          title: l10n.raiseIssue,
          subtitle: 'Report maintenance, water, or electrical issues',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RaiseIssueScreen(tenancy: tenancy),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _TenantServiceTile(
          icon: Icons.folder_shared_outlined,
          accentColor: AppTheme.primaryIndigo,
          title: l10n.myDocuments,
          subtitle: 'View rental agreement, ID proof & paid receipts',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TenantDocumentsScreen(
                tenancy: tenancy,
                bills: bills,
              ),
            ),
          ),
        ),
        if (tenancy.status != TenancyStatus.noticeGiven) ...[
          const SizedBox(height: 10),
          _TenantServiceTile(
            icon: Icons.event_busy_outlined,
            accentColor: AppTheme.primaryBright,
            title: l10n.submitVacateNotice,
            subtitle: 'Notify owner 30 days in advance before move-out',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => VacateNoticeScreen(tenancy: tenancy),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TenantServiceTile extends StatelessWidget {
  const _TenantServiceTile({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: accentColor.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
