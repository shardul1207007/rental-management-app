import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/billing_service.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/network_image_viewer.dart';
import '../../widgets/status_badge.dart';
import 'meter_reading_screen.dart';
import 'payment_verification_screen.dart';
import 'vacate_settlement_screen.dart';

class RoomDetailScreen extends StatelessWidget {
  const RoomDetailScreen({
    super.key,
    required this.property,
    required this.room,
  });

  final Property property;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final tenancyId = room.currentTenancyId;

    if (tenancyId == null) {
      return Scaffold(
        appBar: AppBar(title: Text('Unit ${room.roomNumber}')),
        body: const Center(child: Text('This unit is currently vacant.')),
      );
    }

    return StreamBuilder<Tenancy?>(
      stream: firestore.watchTenancy(tenancyId),
      builder: (context, tenancySnap) {
        final tenancy = tenancySnap.data;

        return StreamBuilder<List<MonthlyBill>>(
          stream: firestore.watchTenancyBills(
            tenancyId,
            ownerId: property.ownerId,
          ),
          builder: (context, billsSnap) {
            final bills = billsSnap.data ?? const [];
            final currentBill = BillingService.selectActiveBillForTenancy(
              tenancy,
              bills,
            );

            final isBeforeFirstRent = tenancy != null &&
                !tenancy.hasFirstRentUnlocked() &&
                currentBill == null;
            final liveStatus = isBeforeFirstRent
                ? (tenancy.depositStatus == DepositPaymentStatus.pendingApproval
                    ? RoomStatus.pendingApproval
                    : (tenancy.isDepositPaid
                        ? RoomStatus.paid
                        : RoomStatus.due))
                : BillingService.computeEffectiveRoomStatus(
                    room,
                    currentBill,
                  );

            if (tenancy != null &&
                tenancy.hasFirstRentUnlocked() &&
                billsSnap.hasData &&
                currentBill == null) {
              Future.microtask(() async {
                try {
                  await firestore.ensureCurrentMonthBillForTenancy(
                    property: property,
                    tenancy: tenancy,
                  );
                } catch (_) {}
              });
            }

            return Scaffold(
              appBar: AppBar(
                title: Text('${room.roomNumber} (${room.category.value})'),
                actions: [
                  PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value != 'delete_mistaken') return;
                      final confirmed = await showConfirmDialog(
                        context,
                        title: 'Delete Mistaken Room?',
                        message:
                            'Delete ${room.roomNumber}, end its current tenancy, and permanently clear all bills and pending fees for this room?',
                        confirmLabel: 'Delete & Clear All',
                        isDestructive: true,
                      );
                      if (!confirmed || !context.mounted) return;
                      final navigator = Navigator.of(context);
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await firestore.deleteRoom(room);
                        navigator.pop();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Deleted ${room.roomNumber} and cleared all its bills.',
                            ),
                          ),
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(content: Text('Delete failed: $e')),
                        );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete_mistaken',
                        child: Text(
                          'Delete Mistaken Room & Clear Bills',
                          style: TextStyle(color: AppTheme.overdueRed),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              body: tenancy == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _TenantOverviewCard(
                          room: room,
                          tenancy: tenancy,
                          liveStatus: liveStatus,
                          currentBill: currentBill,
                        ),
                        if (tenancy.agreedSecurityDeposit > 0) ...[
                          const SizedBox(height: 14),
                          _DepositStatusCard(tenancy: tenancy),
                        ],
                        const SizedBox(height: 14),
                        if (currentBill != null) ...[
                          _CurrentBillCard(
                            property: property,
                            room: room,
                            tenancy: tenancy,
                            bill: currentBill,
                          ),
                          const SizedBox(height: 14),
                        ] else if (!tenancy.hasFirstRentUnlocked()) ...[
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.event_note_rounded,
                                    color: AppTheme.primaryIndigo,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Waiting for Security Deposit first. Once deposit is paid & verified, this month\'s rent opens immediately with a ${tenancy.firstRentGraceDays}-day payment window.',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        _KycAndPhotosCard(tenancy: tenancy),
                        const SizedBox(height: 14),
                        _PaymentHistorySection(bills: bills),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.overdueRed,
                          ),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Vacate Room & Deposit Settlement'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => VacateSettlementScreen(
                                  property: property,
                                  room: room,
                                  tenancy: tenancy,
                                  bills: bills,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}

class _TenantOverviewCard extends StatelessWidget {
  const _TenantOverviewCard({
    required this.room,
    required this.tenancy,
    required this.liveStatus,
    required this.currentBill,
  });

  final Room room;
  final Tenancy tenancy;
  final RoomStatus liveStatus;
  final MonthlyBill? currentBill;

  @override
  Widget build(BuildContext context) {
    final initial = tenancy.tenantName.trim().isNotEmpty
        ? tenancy.tenantName.trim()[0].toUpperCase()
        : 'T';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: AppTheme.softShadow(AppTheme.primaryIndigo),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppTheme.creamWhite.withValues(alpha: 0.16),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppTheme.creamWhite,
                    fontSize: 19,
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
                      tenancy.tenantName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.creamWhite,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tenancy.tenantPhone,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.creamMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.creamSurface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: StatusBadge.fromRoomStatus(
                  liveStatus,
                  overdueDays: currentBill?.overdueDays() ?? 0,
                ),
              ),
            ],
          ),
          if (tenancy.isShop) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.creamWhite.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.creamHighlight.withValues(alpha: 0.22),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Business: ${tenancy.businessName ?? '-'}',
                    style: const TextStyle(
                      color: AppTheme.creamWhite,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'GSTIN: ${tenancy.gstNumber ?? '-'}',
                    style: const TextStyle(
                      color: AppTheme.creamMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  if (room.carpetAreaSqFt != null)
                    Text(
                      'Area: ${room.carpetAreaSqFt!.toStringAsFixed(0)} sq.ft (${room.shopFrontage?.label ?? ''})',
                      style: const TextStyle(
                        color: AppTheme.creamMuted,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.creamWhite.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.creamHighlight.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Monthly Rent',
                        style: TextStyle(
                          color: AppTheme.creamMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(tenancy.agreedMonthlyRent),
                        style: const TextStyle(
                          color: AppTheme.creamWhite,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.creamWhite.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.creamHighlight.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Security Deposit',
                        style: TextStyle(
                          color: AppTheme.creamMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(tenancy.agreedSecurityDeposit),
                        style: const TextStyle(
                          color: AppTheme.creamWhite,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Rent Day Limit After Deposit: ${tenancy.firstRentGraceDays} Day(s)',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.creamHighlight,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Agreement: ${AppDateUtils.formatDate(tenancy.agreementStartDate)} → ${AppDateUtils.formatDate(tenancy.agreementExpiryDate)}',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.creamMuted,
            ),
          ),
          if (room.isAgreementExpiringSoon) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppTheme.creamSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: AgreementExpiryBadge(
                expiryDate: tenancy.agreementExpiryDate,
              ),
            ),
          ],
          if (tenancy.expectedVacateDate != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.infoBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Vacate Notice Submitted — Vacating on ${AppDateUtils.formatDate(tenancy.expectedVacateDate)}',
                style: const TextStyle(
                  color: AppTheme.infoInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DepositStatusCard extends StatelessWidget {
  const _DepositStatusCard({required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    final isPaid = tenancy.isDepositPaid;
    final isPending =
        tenancy.depositStatus == DepositPaymentStatus.pendingApproval;
    final badgeColor = isPaid
        ? AppTheme.paidGreen
        : (isPending
            ? AppTheme.pendingYellow
            : (tenancy.depositStatus == DepositPaymentStatus.rejected
                ? AppTheme.overdueRed
                : AppTheme.secondaryTeal));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Move-In Security Deposit',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                StatusBadge(
                  label: isPaid
                      ? 'PAID AT STARTING ✓'
                      : tenancy.depositStatus.label.toUpperCase(),
                  color: badgeColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Agreed: ${CurrencyFormatter.format(tenancy.agreedSecurityDeposit)}',
                  style: const TextStyle(color: AppTheme.textMuted),
                ),
                Text(
                  'Paid: ${CurrencyFormatter.format(tenancy.depositPaidAmount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
            if (isPending) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.verified_outlined),
                label: const Text('Verify Deposit Payment'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PaymentVerificationScreen.deposit(tenancy: tenancy),
                  ),
                ),
              ),
            ] else if (!isPaid) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Mark Deposit Collected'),
                onPressed: () async {
                  await context.read<FirestoreService>().verifyDepositPayment(
                        tenancy: tenancy,
                        approve: true,
                        approvedAmount: tenancy.depositBalancePending,
                      );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CurrentBillCard extends StatelessWidget {
  const _CurrentBillCard({
    required this.property,
    required this.room,
    required this.tenancy,
    required this.bill,
  });

  final Property property;
  final Room room;
  final Tenancy tenancy;
  final MonthlyBill bill;

  Future<void> _editGraceDays(BuildContext context) async {
    final ctrl = TextEditingController(text: '${tenancy.firstRentGraceDays}');
    final updatedDays = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rent Day Limit After Deposit'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Set how many days after paying deposit the tenant has to pay this month\'s rent:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Days Limit (0–30)',
                hintText: '5',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final val = int.tryParse(ctrl.text.trim());
              if (val != null && val >= 0 && val <= 30) {
                Navigator.of(ctx).pop(val);
              }
            },
            child: const Text('Save Limit'),
          ),
        ],
      ),
    );
    if (updatedDays == null || !context.mounted) return;
    await context.read<FirestoreService>().updateFirstRentGraceDays(
          tenancy: tenancy,
          graceDays: updatedDays,
          currentBill: bill,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Updated rent deadline to $updatedDays day(s) after deposit.',
          ),
        ),
      );
    }
  }

  Future<void> _notifyTenantToPayRent(BuildContext context) async {
    var customNote = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Notify ${tenancy.tenantName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Send a rent payment reminder for ${CurrencyFormatter.format(bill.balancePending)} (Due ${AppDateUtils.formatDate(bill.effectiveDueDate)}).',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              maxLines: 2,
              onChanged: (v) => customNote = v,
              decoration: const InputDecoration(
                labelText: 'Custom Note (Optional)',
                hintText: 'e.g. Kindly pay within 5 days to avoid overdue fee',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: const Text('Send Reminder'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<FirestoreService>().sendRentPaymentReminders(
            bills: [bill],
            customNote: customNote,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text('Rent reminder sent to ${tenancy.tenantName}!'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to notify tenant: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final overdueDays = bill.overdueDays();
    final daysLeft = bill.daysUntilDue();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Billing (${AppDateUtils.formatBillingMonth(bill.billingMonth)})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            if (overdueDays > 0) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.dangerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.overdueRed),
                ),
                child: Text(
                  'Rent Overdue by $overdueDays Day(s) (Due ${AppDateUtils.formatDate(bill.effectiveDueDate)})',
                  style: const TextStyle(
                    color: AppTheme.dangerInk,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            _line('Base Rent', CurrencyFormatter.format(bill.baseRent)),
            if (bill.carryForwardAmount > 0)
              _line('Carry Forward',
                  CurrencyFormatter.format(bill.carryForwardAmount)),
            _line(
              'Light Bill (${bill.unitsConsumed.toStringAsFixed(0)} units)',
              bill.lightBillStatus == LightBillStatus.awaitingReading
                  ? 'Awaiting Reading'
                  : CurrencyFormatter.format(bill.lightBillAmount),
            ),
            const Divider(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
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
                    'Total Payable',
                    CurrencyFormatter.format(bill.totalPayable),
                    bold: true,
                  ),
                  _line(
                    'Amount Paid',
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
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _line(
                    bill.extendedDueDate != null
                        ? 'Extended Due Date'
                        : 'Due Date (Within ${tenancy.firstRentGraceDays}d)',
                    AppDateUtils.formatDate(bill.effectiveDueDate),
                  ),
                ),
                if (!bill.isPaid) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => _editGraceDays(context),
                    icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                    label: const Text('Day Limit'),
                  ),
                ],
              ],
            ),
            if (!bill.isPaid &&
                bill.status != BillStatus.pendingApproval &&
                overdueDays == 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  daysLeft > 0
                      ? 'Overdue starts after ${AppDateUtils.formatDate(bill.effectiveDueDate)} ($daysLeft day(s) left)'
                      : 'Final day today — overdue starts tomorrow',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.warningInk,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.electric_meter_outlined),
                    label: Text(
                      bill.lightBillStatus == LightBillStatus.awaitingReading
                          ? 'Enter Meter Reading'
                          : 'Edit Meter Reading',
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MeterReadingScreen(
                          property: property,
                          bill: bill,
                        ),
                      ),
                    ),
                  ),
                ),
                if (bill.status == BillStatus.pendingApproval) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text('Verify Payment'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PaymentVerificationScreen(bill: bill),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (!bill.isPaid &&
                bill.status != BillStatus.pendingApproval &&
                bill.balancePending > 0.01) ...[
              const SizedBox(height: 10),
              ElevatedButton.icon(
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Notify Tenant to Pay Rent'),
                onPressed: () => _notifyTenantToPayRent(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _line(String label, String val, {bool bold = false, Color? valColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textMuted)),
          Text(
            val,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valColor ?? AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _KycAndPhotosCard extends StatelessWidget {
  const _KycAndPhotosCard({required this.tenancy});

  final Tenancy tenancy;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    return StreamBuilder<List<IssueNotice>>(
      stream: firestore.watchTenantIssues(
        tenancy.id,
        ownerId: tenancy.ownerId,
      ),
      builder: (context, snap) {
        final kycDocs = (snap.data ?? const [])
            .where(
              (i) => i.type == IssueNoticeType.kycDocument && i.photoUrl != null,
            )
            .toList();

        String? latestByType(TenantDocumentType type, String? directUrl) {
          for (final rec in kycDocs) {
            if (rec.description == type.value) return rec.photoUrl;
          }
          return directUrl;
        }

        final aadhaarUrl = latestByType(
          TenantDocumentType.aadhaar,
          tenancy.aadhaarCardUrl ?? tenancy.idProofUrl,
        );
        final panUrl = latestByType(
          TenantDocumentType.pan,
          tenancy.panCardUrl,
        );
        final otherDocs = kycDocs
            .where((d) => d.description == TenantDocumentType.other.value)
            .toList();

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'KYC, Rules Sign-Off & Move-In Photos',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text('Native Address: ${tenancy.nativeAddress}'),
                Text(
                  'Emergency: ${tenancy.emergencyContactName} (${tenancy.emergencyContactPhone})',
                ),
                Text(
                  'House Rules Accepted: ${tenancy.rulesAcceptedAt != null ? AppDateUtils.formatDateTime(tenancy.rulesAcceptedAt) : 'Pending Tenant Sign-Off'}',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (aadhaarUrl != null)
                      NetworkImageThumbnail(
                        imageUrl: aadhaarUrl,
                        caption: 'Aadhaar Card',
                      ),
                    if (panUrl != null)
                      NetworkImageThumbnail(
                        imageUrl: panUrl,
                        caption: 'PAN Card',
                      ),
                    if (tenancy.agreementDocUrl != null)
                      NetworkImageThumbnail(
                        imageUrl: tenancy.agreementDocUrl!,
                        caption: 'Rental Agreement',
                      ),
                    if (tenancy.shopActLicenseUrl != null)
                      NetworkImageThumbnail(
                        imageUrl: tenancy.shopActLicenseUrl!,
                        caption: 'Shop Act / Gumasta',
                      ),
                    if (otherDocs.isEmpty && tenancy.otherDocUrl != null)
                      NetworkImageThumbnail(
                        imageUrl: tenancy.otherDocUrl!,
                        caption: 'Other KYC',
                      ),
                    for (final d in otherDocs)
                      NetworkImageThumbnail(
                        imageUrl: d.photoUrl!,
                        caption: d.title,
                      ),
                    for (var i = 0; i < tenancy.moveInPhotoUrls.length; i++)
                      NetworkImageThumbnail(
                        imageUrl: tenancy.moveInPhotoUrls[i],
                        caption: 'Move-In Photo ${i + 1}',
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PaymentHistorySection extends StatelessWidget {
  const _PaymentHistorySection({required this.bills});

  final List<MonthlyBill> bills;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Monthly Payment History',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (bills.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No bills generated yet.',
                  style: TextStyle(color: AppTheme.textMuted),
                ),
              )
            else
              for (final b in bills)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.creamSubtle.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppDateUtils.formatBillingMonth(b.billingMonth),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Total ${CurrencyFormatter.format(b.totalPayable)} • Paid ${CurrencyFormatter.format(b.amountPaid)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(
                        label: b.status.value.toUpperCase(),
                        color: b.isPaid
                            ? AppTheme.paidGreen
                            : b.status == BillStatus.pendingApproval
                                ? AppTheme.pendingYellow
                                : AppTheme.overdueRed,
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
