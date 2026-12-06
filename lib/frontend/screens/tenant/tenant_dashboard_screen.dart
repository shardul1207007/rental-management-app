import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../localization/app_localizations.dart';
import '../../../backend/services/billing_service.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/broadcast_banner.dart';
import '../../widgets/language_selector.dart';
import '../../widgets/network_image_viewer.dart';
import '../../widgets/status_badge.dart';
import '../../../backend/providers/auth_provider.dart';
import '../discovery/vacancy_finder_screen.dart';
import 'partial_payment_request_screen.dart';
import 'raise_issue_screen.dart';
import 'submit_payment_screen.dart';
import 'tenant_documents_screen.dart';
import 'vacate_notice_screen.dart';

class TenantDashboardScreen extends StatefulWidget {
  const TenantDashboardScreen({
    super.key,
    required this.user,
    required this.tenancy,
  });

  static final Set<String> _ensuredMonthKeys = <String>{};

  final User user;
  final Tenancy tenancy;

  @override
  State<TenantDashboardScreen> createState() => _TenantDashboardScreenState();
}

class _TenantDashboardScreenState extends State<TenantDashboardScreen> {
  int _selectedTabIndex = 0;
  final Set<String> _dismissedReminderIds = <String>{};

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
      tenantUid: tenancy.tenantUid ?? widget.user.id,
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

  String _titleForTab(AppLocalizations l10n) {
    switch (_selectedTabIndex) {
      case 1:
        return 'Pay Rent';
      case 2:
        return 'Pay Light Bill';
      case 3:
        return 'Upload Documents';
      case 4:
        return '1-Month Vacate Notice';
      case 0:
      default:
        return l10n.tr('tenant_dashboard');
    }
  }

  void _switchTab(int index) {
    if (_selectedTabIndex == index) return;
    setState(() => _selectedTabIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();
    final tenancy = widget.tenancy;
    final user = widget.user;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _titleForTab(l10n),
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
              if (v == 'issues') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RaiseIssueScreen(tenancy: tenancy),
                  ),
                );
              } else if (v == 'finder') {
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
                value: 'issues',
                child: Text(l10n.raiseIssue),
              ),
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
                if (TenantDashboardScreen._ensuredMonthKeys.add(ensureKey)) {
                  Future.microtask(() async {
                    try {
                      await firestore.ensureCurrentMonthBillForTenancy(
                        property: property,
                        tenancy: tenancy,
                      );
                    } catch (_) {
                      TenantDashboardScreen._ensuredMonthKeys.remove(ensureKey);
                    }
                  });
                }
              }

              final effectiveBill = currentBill ??
                  (rentUnlocked
                      ? _buildDraftRentBill(tenancy, property)
                      : null);

              return StreamBuilder<List<PartialRequest>>(
                stream: firestore.watchTenantPartialRequests(
                  tenancy.id,
                  tenantUid: user.id,
                ),
                builder: (context, partialSnap) {
                  final partialRequests = partialSnap.data ?? const [];

                  return StreamBuilder<List<IssueNotice>>(
                    stream: firestore.watchTenantIssues(
                      tenancy.id,
                      tenantUid: user.id,
                    ),
                    builder: (context, issuesSnap) {
                      final tenantIssues = issuesSnap.data ?? const [];
                      final activeReminders = tenantIssues
                          .where(
                            (i) =>
                                i.type == IssueNoticeType.rentReminder &&
                                effectiveBill != null &&
                                !effectiveBill.isPaid &&
                                effectiveBill.status !=
                                    BillStatus.pendingApproval &&
                                (i.billingMonth.isEmpty ||
                                    i.billingMonth ==
                                        effectiveBill.billingMonth) &&
                                !_dismissedReminderIds.contains(i.id),
                          )
                          .toList();
                      final latestReminder = activeReminders.isNotEmpty
                          ? activeReminders.first
                          : null;

                      void payFromReminder() {
                        if (effectiveBill == null) {
                          _switchTab(1);
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SubmitPaymentScreen(bill: effectiveBill),
                          ),
                        );
                      }

                      void dismissReminder() {
                        if (latestReminder == null) return;
                        setState(() {
                          _dismissedReminderIds.add(latestReminder.id);
                        });
                      }

                      return switch (_selectedTabIndex) {
                        1 => _TenantRentTab(
                            tenancy: tenancy,
                            bill: effectiveBill,
                            rentUnlocked: rentUnlocked,
                            partialRequests: partialRequests,
                            rentReminder: latestReminder,
                            onPayReminder: payFromReminder,
                            onDismissReminder: dismissReminder,
                            l10n: l10n,
                          ),
                        2 => _TenantLightBillTab(
                            tenancy: tenancy,
                            property: property,
                            bill: effectiveBill ??
                                _buildDraftRentBill(tenancy, property),
                            allBills: bills,
                          ),
                        3 => TenantDocumentsView(
                            tenancy: tenancy,
                            bills: bills,
                            preloadedIssues: tenantIssues,
                          ),
                        4 => TenantVacateNoticeView(
                            tenancy: tenancy,
                          ),
                        _ => _TenantHomeTab(
                            tenancy: tenancy,
                            property: property,
                            currentBill: effectiveBill,
                            rentUnlocked: rentUnlocked,
                            tenantIssues: tenantIssues,
                            rentReminder: latestReminder,
                            onPayReminder: payFromReminder,
                            onDismissReminder: dismissReminder,
                            onSelectTab: _switchTab,
                            l10n: l10n,
                          ),
                      };
                    },
                  );
                },
              );
            },
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: _switchTab,
        backgroundColor: AppTheme.creamSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppTheme.primaryIndigo.withValues(alpha: 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: AppTheme.primaryIndigo),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.payments_outlined),
            selectedIcon:
                Icon(Icons.payments_rounded, color: AppTheme.primaryIndigo),
            label: 'Rent',
          ),
          NavigationDestination(
            icon: Icon(Icons.electric_bolt_outlined),
            selectedIcon:
                Icon(Icons.electric_bolt_rounded, color: AppTheme.primaryIndigo),
            label: 'Light Bill',
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon:
                Icon(Icons.badge_rounded, color: AppTheme.primaryIndigo),
            label: 'Docs',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_busy_outlined),
            selectedIcon:
                Icon(Icons.event_busy_rounded, color: AppTheme.primaryIndigo),
            label: 'Vacate',
          ),
        ],
      ),
    );
  }
}

class _TenantHomeTab extends StatelessWidget {
  const _TenantHomeTab({
    required this.tenancy,
    required this.property,
    required this.currentBill,
    required this.rentUnlocked,
    required this.tenantIssues,
    this.rentReminder,
    this.onPayReminder,
    this.onDismissReminder,
    required this.onSelectTab,
    required this.l10n,
  });

  final Tenancy tenancy;
  final Property? property;
  final MonthlyBill? currentBill;
  final bool rentUnlocked;
  final List<IssueNotice> tenantIssues;
  final IssueNotice? rentReminder;
  final VoidCallback? onPayReminder;
  final VoidCallback? onDismissReminder;
  final ValueChanged<int> onSelectTab;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final overdueDays = currentBill?.overdueDays() ?? 0;
    final daysLeft = currentBill?.daysUntilDue() ?? tenancy.firstRentGraceDays;
    final bill = currentBill;

    final rentBadgeText = !rentUnlocked
        ? 'DEPOSIT 1ST'
        : (bill == null || bill.isPaid)
            ? 'PAID ✓'
            : bill.status == BillStatus.pendingApproval
                ? 'VERIFYING'
                : overdueDays > 0
                    ? 'OVERDUE ${overdueDays}D'
                    : (daysLeft > 0 ? '${daysLeft}D LEFT' : 'DUE TODAY');

    final rentBadgeColor = !rentUnlocked
        ? AppTheme.secondaryTeal
        : (bill == null || bill.isPaid)
            ? AppTheme.paidGreen
            : bill.status == BillStatus.pendingApproval
                ? AppTheme.pendingYellow
                : (overdueDays > 0 ? AppTheme.overdueRed : AppTheme.primaryIndigo);

    final rentSubtitle = !rentUnlocked
        ? 'Deposit ${CurrencyFormatter.format(tenancy.depositBalancePending)} due first'
        : bill!.isPaid
            ? '${AppDateUtils.formatBillingMonth(bill.billingMonth)} rent paid ✓'
            : overdueDays > 0
                ? '${CurrencyFormatter.format(bill.balancePending)} overdue by ${overdueDays}d'
                : '${CurrencyFormatter.format(bill.balancePending)} • Within ${tenancy.firstRentGraceDays}d limit';

    final lightReady =
        bill != null && bill.lightBillStatus == LightBillStatus.ready;
    final lightSubtitle = bill == null
        ? 'Meter & monthly charges'
        : lightReady
            ? '${CurrencyFormatter.format(bill.lightBillAmount)} (${bill.unitsConsumed.toStringAsFixed(0)} units)'
            : 'Opening: ${bill.meterPrevReading.toStringAsFixed(0)} units • Awaiting reading';

    final lightBadgeText = bill == null
        ? 'METER'
        : bill.isPaid
            ? 'PAID ✓'
            : lightReady
                ? (bill.lightBillAmount > 0 ? 'READY' : '₹0 DUE')
                : 'AWAITING';

    final lightBadgeColor = (bill != null && bill.isPaid)
        ? AppTheme.paidGreen
        : lightReady
            ? AppTheme.primaryBright
            : AppTheme.pendingYellow;

    final kycDocs = tenantIssues
        .where((i) => i.type == IssueNoticeType.kycDocument && i.photoUrl != null)
        .toList();
    final hasAadhaar =
        ((tenancy.aadhaarCardUrl ?? tenancy.idProofUrl)?.isNotEmpty ?? false) ||
            kycDocs.any((d) => d.description == TenantDocumentType.aadhaar.value);
    final hasPan = (tenancy.panCardUrl?.isNotEmpty ?? false) ||
        kycDocs.any((d) => d.description == TenantDocumentType.pan.value);
    final docsBadgeText = (hasAadhaar && hasPan)
        ? 'BOTH ✓'
        : (hasAadhaar || hasPan ? '1 OF 2 ✓' : 'UPLOAD IDs');
    final docsBadgeColor =
        (hasAadhaar && hasPan) ? AppTheme.paidGreen : AppTheme.secondaryTeal;

    final vacateSubmitted = tenancy.status == TenancyStatus.noticeGiven;
    final vacateBadgeText = vacateSubmitted ? 'ACTIVE ✓' : '30D NOTICE';
    final vacateBadgeColor =
        vacateSubmitted ? AppTheme.noticeBlue : AppTheme.vacantGrey;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (property != null && property!.hasActiveBroadcast) ...[
          BroadcastAlertBanner(
            title: property!.activeBroadcastTitle ?? 'Owner Notice',
            message: property!.activeBroadcastMessage!,
            sentAt: property!.activeBroadcastAt,
          ),
          const SizedBox(height: 14),
        ],
        if (rentReminder != null) ...[
          _RentReminderAlertBanner(
            reminder: rentReminder!,
            onPayNow: onPayReminder,
            onDismiss: onDismissReminder,
          ),
          const SizedBox(height: 14),
        ],
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: AppTheme.heroGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppTheme.creamWhite.withValues(alpha: 0.16),
                    child: Text(
                      tenancy.tenantName.isNotEmpty
                          ? tenancy.tenantName[0].toUpperCase()
                          : 'T',
                      style: const TextStyle(
                        color: AppTheme.creamWhite,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome, ${tenancy.tenantName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.creamWhite,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${property?.name ?? 'Your Residence'} • Unit ${tenancy.roomNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.creamMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HeroChip(
                    icon: Icons.shield_outlined,
                    label: tenancy.isDepositPaid
                        ? 'Deposit Paid ✓'
                        : (tenancy.isDepositSubmitted
                            ? 'Deposit Verifying'
                            : 'Deposit Due: ${CurrencyFormatter.format(tenancy.depositBalancePending)}'),
                  ),
                  _HeroChip(
                    icon: Icons.payments_outlined,
                    label: !rentUnlocked
                        ? 'Rent unlocks after deposit'
                        : (bill?.isPaid ?? false)
                            ? 'Rent Paid ✓'
                            : overdueDays > 0
                                ? 'Rent Overdue by ${overdueDays}d'
                                : 'Rent Window: ${tenancy.firstRentGraceDays}d (${daysLeft}d left)',
                  ),
                ],
              ),
            ],
          ),
        ),
        if (tenancy.agreedSecurityDeposit > 0 &&
            !tenancy.isDepositSubmittedOrPaid) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.warningBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.warningBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: AppTheme.warningInk,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Step 1: Security Deposit Pending',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.warningInk,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        'Pay ${CurrencyFormatter.format(tenancy.depositBalancePending)} first to unlock monthly rent.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.warningInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.secondaryTeal,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SubmitPaymentScreen.deposit(tenancy: tenancy),
                    ),
                  ),
                  child: const Text('Pay Deposit'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'Tenant Services & Quick Tabs',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Select any activity icon or tap its button to perform that task.',
          style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HomeHubIconCard(
                  icon: Icons.payments_rounded,
                  accentColor: overdueDays > 0
                      ? AppTheme.overdueRed
                      : AppTheme.primaryIndigo,
                  title: 'Pay Rent',
                  subtitle: rentSubtitle,
                  badgeText: rentBadgeText,
                  badgeColor: rentBadgeColor,
                  buttonLabel: !rentUnlocked
                      ? 'Pay Deposit First'
                      : (bill?.isPaid ?? false)
                          ? 'View Rent'
                          : 'Pay Rent',
                  onTap: () => onSelectTab(1),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HomeHubIconCard(
                  icon: Icons.electric_bolt_rounded,
                  accentColor: AppTheme.primaryBright,
                  title: 'Pay Light Bill',
                  subtitle: lightSubtitle,
                  badgeText: lightBadgeText,
                  badgeColor: lightBadgeColor,
                  buttonLabel: lightReady &&
                          bill.lightBillAmount > 0 &&
                          !bill.isPaid &&
                          bill.status != BillStatus.pendingApproval
                      ? 'Pay Light Bill'
                      : 'Open Light Bill',
                  onTap: () => onSelectTab(2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HomeHubIconCard(
                  icon: Icons.badge_rounded,
                  accentColor: AppTheme.secondaryTeal,
                  title: 'Upload Documents',
                  subtitle: 'Aadhaar Card, PAN Card & KYC proofs',
                  badgeText: docsBadgeText,
                  badgeColor: docsBadgeColor,
                  buttonLabel: 'Upload Aadhaar / PAN',
                  onTap: () => onSelectTab(3),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HomeHubIconCard(
                  icon: Icons.event_busy_rounded,
                  accentColor: AppTheme.noticeBlue,
                  title: 'Vacate Notice',
                  subtitle: vacateSubmitted && tenancy.expectedVacateDate != null
                      ? 'Vacating ${AppDateUtils.formatDate(tenancy.expectedVacateDate)}'
                      : 'Notify owner 1 month before move-out',
                  badgeText: vacateBadgeText,
                  badgeColor: vacateBadgeColor,
                  buttonLabel: vacateSubmitted ? 'View Notice' : 'Notify Owner',
                  onTap: () => onSelectTab(4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _TenantServiceTile(
          icon: Icons.build_circle_outlined,
          accentColor: AppTheme.pendingYellow,
          title: l10n.raiseIssue,
          subtitle: 'Report water, electrical, plumbing, or lock issues',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => RaiseIssueScreen(tenancy: tenancy),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.creamWhite.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppTheme.creamHighlight.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppTheme.creamHighlight),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.creamWhite,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeHubIconCard extends StatelessWidget {
  const _HomeHubIconCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.badgeColor,
    required this.buttonLabel,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color badgeColor;
  final String buttonLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.creamSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.32), width: 1.2),
        boxShadow: AppTheme.softShadow(accentColor),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: accentColor, size: 22),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                    height: 1.3,
                  ),
                ),
                const Spacer(),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: AppTheme.creamWhite,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: onTap,
                    child: Text(
                      buttonLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TenantRentTab extends StatelessWidget {
  const _TenantRentTab({
    required this.tenancy,
    required this.bill,
    required this.rentUnlocked,
    required this.partialRequests,
    this.rentReminder,
    this.onPayReminder,
    this.onDismissReminder,
    required this.l10n,
  });

  final Tenancy tenancy;
  final MonthlyBill? bill;
  final bool rentUnlocked;
  final List<PartialRequest> partialRequests;
  final IssueNotice? rentReminder;
  final VoidCallback? onPayReminder;
  final VoidCallback? onDismissReminder;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (rentReminder != null) ...[
          _RentReminderAlertBanner(
            reminder: rentReminder!,
            onPayNow: onPayReminder,
            onDismiss: onDismissReminder,
          ),
          const SizedBox(height: 14),
        ],
        _PaymentJourneyBanner(
          tenancy: tenancy,
          rentUnlocked: rentUnlocked || bill != null,
          currentCyclePaid: bill?.isPaid ?? false,
          currentBill: bill,
        ),
        const SizedBox(height: 14),
        if (tenancy.agreedSecurityDeposit > 0) ...[
          _TenantDepositCard(tenancy: tenancy),
          const SizedBox(height: 14),
        ],
        if (bill != null)
          _TenantBillCard(
            bill: bill!,
            tenancy: tenancy,
            l10n: l10n,
          )
        else
          _UpcomingFirstRentCard(tenancy: tenancy),
        if (partialRequests.isNotEmpty) ...[
          const SizedBox(height: 14),
          _LatestPartialRequestStatusCard(request: partialRequests.first),
        ],
      ],
    );
  }
}

class _TenantLightBillTab extends StatelessWidget {
  const _TenantLightBillTab({
    required this.tenancy,
    required this.property,
    required this.bill,
    required this.allBills,
  });

  final Tenancy tenancy;
  final Property? property;
  final MonthlyBill bill;
  final List<MonthlyBill> allBills;

  @override
  Widget build(BuildContext context) {
    final isReady = bill.lightBillStatus == LightBillStatus.ready;
    final isPendingVerification = bill.status == BillStatus.pendingApproval;
    final isSettled = bill.isPaid;
    final lightPayable = math.min(bill.balancePending, bill.lightBillAmount);
    final ratePerUnit =
        property?.rateForCategory(tenancy.roomCategory) ??
        bill.electricityRatePerUnit;

    final pastLightBills = allBills
        .where((b) => b.id != bill.id && b.lightBillAmount > 0)
        .toList();

    return ListView(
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
                  Icons.electric_bolt_rounded,
                  color: AppTheme.creamHighlight,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Light Bill (${AppDateUtils.formatBillingMonth(bill.billingMonth)})',
                      style: const TextStyle(
                        color: AppTheme.creamWhite,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isReady
                          ? '${bill.unitsConsumed.toStringAsFixed(0)} units @ ₹${ratePerUnit.toStringAsFixed(0)}/unit'
                          : 'Opening reading: ${bill.meterPrevReading.toStringAsFixed(0)} • Rate: ₹${ratePerUnit.toStringAsFixed(0)}/unit',
                      style: const TextStyle(
                        color: AppTheme.creamMuted,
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
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Electricity Meter & Charges',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    StatusBadge(
                      label: isSettled
                          ? 'PAID ✓'
                          : isPendingVerification
                              ? 'VERIFYING'
                              : isReady
                                  ? 'READY TO PAY'
                                  : 'AWAITING READING',
                      color: isSettled
                          ? AppTheme.paidGreen
                          : isPendingVerification
                              ? AppTheme.pendingYellow
                              : isReady
                                  ? AppTheme.primaryBright
                                  : AppTheme.secondaryTeal,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _line(
                  'Previous Meter Reading',
                  '${bill.meterPrevReading.toStringAsFixed(0)} units',
                ),
                _line(
                  'Current Meter Reading',
                  isReady
                      ? '${bill.meterCurrReading.toStringAsFixed(0)} units'
                      : 'Pending owner entry',
                ),
                _line(
                  'Units Consumed',
                  isReady ? '${bill.unitsConsumed.toStringAsFixed(0)} units' : '-',
                ),
                _line(
                  'Billing Type',
                  bill.isFlatLightBill
                      ? 'Flat Monthly Charge'
                      : '₹${ratePerUnit.toStringAsFixed(0)} / unit',
                ),
                const Divider(height: 16),
                _line(
                  'Light Bill Amount',
                  isReady
                      ? CurrencyFormatter.format(bill.lightBillAmount)
                      : 'Pending Reading',
                  bold: true,
                  valColor: isReady && bill.lightBillAmount > 0
                      ? AppTheme.overdueRed
                      : AppTheme.textPrimary,
                ),
                if (bill.meterPhotoUrl != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Meter Photo',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  NetworkImageThumbnail(
                    imageUrl: bill.meterPhotoUrl!,
                    caption: 'Meter Reading - ${bill.roomNumber}',
                  ),
                ],
                const SizedBox(height: 14),
                if (isSettled)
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
                        Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: AppTheme.paidGreen,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'This Month\'s Light Bill Is Settled',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.successInk,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isPendingVerification)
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
                        Icon(
                          Icons.hourglass_top_rounded,
                          size: 18,
                          color: AppTheme.pendingYellow,
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Payment Proof Submitted — Under Owner Verification',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.warningInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (isReady && lightPayable > 0.01) ...[
                  ElevatedButton.icon(
                    icon: const Icon(Icons.electric_bolt_rounded),
                    label: Text(
                      'Pay Light Bill (${CurrencyFormatter.format(lightPayable)})',
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SubmitPaymentScreen.lightBill(
                          bill: bill,
                          amountOverride: lightPayable,
                        ),
                      ),
                    ),
                  ),
                  if (bill.balancePending > lightPayable + 0.01) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.payment_rounded),
                      label: Text(
                        'Pay Rent + Light Bill Together (${CurrencyFormatter.format(bill.balancePending)})',
                      ),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SubmitPaymentScreen(bill: bill),
                        ),
                      ),
                    ),
                  ],
                ] else if (isReady)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.infoBorder),
                    ),
                    child: const Text(
                      'No extra electricity charge (₹0) added for this month.',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.infoInk,
                      ),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.infoBorder),
                    ),
                    child: const Text(
                      'Waiting for owner to enter current electricity meter reading. Once entered, tap Pay Light Bill right here.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.infoInk,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.electric_bolt_outlined),
                    onPressed: null,
                    label: const Text('Pay Light Bill (Awaiting Reading)'),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (pastLightBills.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Past Light Bills',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (final b in pastLightBills)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(
                  Icons.electric_meter_outlined,
                  color: AppTheme.primaryBright,
                ),
                title: Text(AppDateUtils.formatBillingMonth(b.billingMonth)),
                subtitle: Text(
                  '${b.meterPrevReading.toStringAsFixed(0)} → ${b.meterCurrReading.toStringAsFixed(0)} (${b.unitsConsumed.toStringAsFixed(0)} units)',
                ),
                trailing: Text(
                  CurrencyFormatter.format(b.lightBillAmount),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ],
      ],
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
                  _line(
                    l10n.tr('base_rent'),
                    CurrencyFormatter.format(bill.baseRent),
                  ),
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
                    _line(
                      'Paid So Far',
                      CurrencyFormatter.format(bill.amountPaid),
                    ),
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
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 18,
                      color: AppTheme.pendingYellow,
                    ),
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
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: AppTheme.paidGreen,
                    ),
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
    final currentMonthLabel = AppDateUtils.formatBillingMonth(
      AppDateUtils.billingMonthKey(DateTime.now()),
    );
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
                'First complete Step 1 (Security Deposit). Right after your deposit is paid, your payment option for $currentMonthLabel rent (${CurrencyFormatter.format(tenancy.agreedMonthlyRent)}) + Light Bill unlocks with a ${tenancy.firstRentGraceDays}-day payment window.',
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
              color:
                  isPending ? AppTheme.pendingYellow : AppTheme.secondaryTeal,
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
                    Icon(
                      Icons.hourglass_top_rounded,
                      size: 18,
                      color: AppTheme.pendingYellow,
                    ),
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

class _RentReminderAlertBanner extends StatelessWidget {
  const _RentReminderAlertBanner({
    required this.reminder,
    this.onPayNow,
    this.onDismiss,
  });

  final IssueNotice reminder;
  final VoidCallback? onPayNow;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.warningBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.warningBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.pendingYellow.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: AppTheme.warningInk,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: AppTheme.warningInk,
                      ),
                    ),
                    Text(
                      'Sent by Owner • ${AppDateUtils.formatDateTime(reminder.createdAt)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warningInk,
                      ),
                    ),
                  ],
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppTheme.warningInk,
                  ),
                  onPressed: onDismiss,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            reminder.description,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.warningInk,
              height: 1.35,
            ),
          ),
          if (onPayNow != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryIndigo,
                  foregroundColor: AppTheme.creamWhite,
                  minimumSize: const Size(0, 38),
                ),
                icon: const Icon(Icons.payment_rounded, size: 18),
                label: const Text('Pay Rent Now'),
                onPressed: onPayNow,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
