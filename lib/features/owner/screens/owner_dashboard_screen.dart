import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/enums.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/billing_service.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/services/messaging_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/broadcast_banner.dart';
import '../../../widgets/confirm_dialog.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/language_selector.dart';
import '../../../widgets/status_badge.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/owner_provider.dart';
import 'add_tenant_screen.dart';
import 'broadcast_alert_screen.dart';
import 'house_rules_manager_screen.dart';
import 'inquiries_inbox_screen.dart';
import 'issues_manager_screen.dart';
import 'partial_requests_screen.dart';
import 'payment_verification_screen.dart';
import 'property_settings_screen.dart';
import 'property_setup_wizard_screen.dart';
import 'reports_archive_screen.dart';
import 'room_detail_screen.dart';

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({
    super.key,
    required this.owner,
    required this.property,
    required this.allProperties,
  });

  final User owner;
  final Property property;
  final List<Property> allProperties;

  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  static final Set<String> _notifiedInquiryIds = <String>{};
  static final Set<String> _notifiedDepositIds = <String>{};
  static final Set<String> _cleanedPrematureBillIds = <String>{};

  RoomCategory? _selectedCategory; // null means All
  late String _currentMonth;
  late Stream<List<Room>> _roomsStream;
  late Stream<List<MonthlyBill>> _billsStream;
  StreamSubscription<List<Inquiry>>? _inquiriesSub;
  StreamSubscription<List<Tenancy>>? _tenanciesSub;
  List<Inquiry> _inquiries = const [];
  List<Tenancy> _activeTenancies = const [];
  List<Room> _latestRooms = const [];
  String? _inquiriesError;
  bool _hasSeededInquiries = false;

  @override
  void initState() {
    super.initState();
    _currentMonth = AppDateUtils.billingMonthKey(DateTime.now());
    _initStreams();
  }

  void _initStreams() {
    final firestore = context.read<FirestoreService>();
    _roomsStream = firestore.watchPropertyRooms(
      widget.property.id,
      ownerId: widget.property.ownerId,
    );
    _billsStream = firestore.watchPropertyBills(
      propertyId: widget.property.id,
      ownerId: widget.property.ownerId,
    );

    _inquiriesSub?.cancel();
    _hasSeededInquiries = false;
    _inquiriesError = null;
    _inquiriesSub = firestore
        .watchOwnerInquiries(widget.property.ownerId)
        .listen(
      _onInquiriesUpdated,
      onError: (Object error) {
        if (mounted) {
          setState(() => _inquiriesError = error.toString());
        }
      },
    );

    _tenanciesSub?.cancel();
    _tenanciesSub = firestore
        .watchOwnerActiveTenancies(widget.property.ownerId)
        .listen(_onTenanciesUpdated, onError: (_) {});
  }

  void _onTenanciesUpdated(List<Tenancy> list) {
    final pendingDeposits = list
        .where((t) => t.depositStatus == DepositPaymentStatus.pendingApproval)
        .toList();
    final messaging = context.read<MessagingService>();
    for (final t in pendingDeposits) {
      if (_notifiedDepositIds.add(t.id)) {
        messaging.showLocalNotification(
          title: 'Security Deposit Paid (${t.roomNumber})',
          body:
              '${t.tenantName} uploaded a security deposit payment proof for verification.',
          payload: 'deposit:${t.id}',
        );
      }
    }
    if (mounted) {
      setState(() => _activeTenancies = list);
    }
  }

  void _onInquiriesUpdated(List<Inquiry> list) {
    final newOnes =
        list.where((i) => i.status == InquiryStatus.newInquiry).toList();
    final messaging = context.read<MessagingService>();
    final isInitial = !_hasSeededInquiries;
    _hasSeededInquiries = true;

    for (final inq in newOnes) {
      if (_notifiedInquiryIds.contains(inq.id)) continue;
      final age = DateTime.now().difference(inq.createdAt);
      if (!isInitial || age.inHours < 24) {
        _notifiedInquiryIds.add(inq.id);
        messaging.showLocalNotification(
          title: 'New Visit Inquiry: ${inq.roomNumber}',
          body:
              '${inq.seekerName} wants to visit ${inq.roomCategory.value} (${inq.propertyName}).',
          payload: 'inquiry:${inq.id}',
        );
        if (!isInitial && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'New visit request from ${inq.seekerName} for ${inq.roomNumber}',
              ),
              action: SnackBarAction(
                label: 'VIEW',
                onPressed: () => _openInquiriesInbox(context),
              ),
            ),
          );
        }
      }
    }

    if (mounted) {
      setState(() {
        _inquiries = list;
        _inquiriesError = null;
      });
    }
  }

  void _openInquiriesInbox(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InquiriesInboxScreen(
          property: widget.property,
          rooms: _latestRooms,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _inquiriesSub?.cancel();
    _tenanciesSub?.cancel();
    super.dispose();
  }

  Widget _buildDepositApprovalCard(List<Tenancy> pendingDeposits) {
    final latest = pendingDeposits.first;
    final count = pendingDeposits.length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PaymentVerificationScreen.deposit(tenancy: latest),
          ),
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: AppTheme.warningBg,
            border: Border(
              left: BorderSide(color: AppTheme.pendingYellow, width: 5),
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.pendingYellow.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: AppTheme.warningInk,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? '1 Deposit Payment Pending Verification'
                          : '$count Deposit Payments Pending',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${latest.tenantName} • ${latest.roomNumber} (${CurrencyFormatter.format(latest.depositBalancePending)})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.pendingYellow,
                  foregroundColor: AppTheme.creamWhite,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PaymentVerificationScreen.deposit(tenancy: latest),
                  ),
                ),
                child: const Text('Verify'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAwaitingMoveInCard(
    List<Tenancy> awaitingMoveIn,
    List<Room> rooms,
  ) {
    final latest = awaitingMoveIn.first;
    final count = awaitingMoveIn.length;
    final matchedRoom = rooms.cast<Room?>().firstWhere(
          (r) => r?.id == latest.roomId,
          orElse: () => null,
        );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: matchedRoom == null
            ? null
            : () => _promptConfirmMoveIn(matchedRoom, latest),
        child: Container(
          decoration: const BoxDecoration(
            color: AppTheme.infoBg,
            border: Border(
              left: BorderSide(color: AppTheme.primaryIndigo, width: 5),
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryIndigo.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.luggage_rounded,
                  color: AppTheme.primaryIndigo,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? 'Deposit Paid ✓ • Ready to Move In'
                          : '$count Tenants Ready to Move In',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${latest.tenantName} (${latest.roomNumber}) — Confirm stay start day when tenant arrives to unlock 1st month rent.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryIndigo,
                  foregroundColor: AppTheme.creamWhite,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: matchedRoom == null
                    ? null
                    : () => _promptConfirmMoveIn(matchedRoom, latest),
                child: const Text('Moved In'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptConfirmMoveIn(Room room, Tenancy tenancy) async {
    var selectedDate = DateTime.now();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Confirm Move-In — ${room.roomNumber}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'When ${tenancy.tenantName} officially starts staying in ${room.roomNumber}, 1st Month Rent (${CurrencyFormatter.format(tenancy.agreedMonthlyRent)}) opens from that day, and the next rent comes 30 days later.',
                style: const TextStyle(fontSize: 13.5, height: 1.35),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_rounded, size: 17),
                label: Text(
                  'Stay Start Date: ${AppDateUtils.formatDate(selectedDate)}',
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setDialogState(() => selectedDate = picked);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Not Yet'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm Move-In'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await firestore.confirmTenantMoveIn(
        property: widget.property,
        room: room,
        tenancy: tenancy,
        moveInDate: selectedDate,
      );
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Move-in confirmed for ${room.roomNumber} on ${AppDateUtils.formatDate(selectedDate)} — 1st Month Rent is now active!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not confirm move-in: $e')),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant OwnerDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.property.id != widget.property.id) {
      _initStreams();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();
    final ownerProvider = context.read<OwnerStateProvider>();
    final currentMonth = _currentMonth;
    final newInquiries =
        _inquiries.where((i) => i.status == InquiryStatus.newInquiry).toList();
    final propertyTenancies = _activeTenancies
        .where((t) => t.propertyId == widget.property.id)
        .toList();
    final pendingDeposits = propertyTenancies
        .where((t) => t.depositStatus == DepositPaymentStatus.pendingApproval)
        .toList();
    final awaitingMoveIn =
        propertyTenancies.where((t) => t.isWaitingForMoveIn).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.property.name,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              '${widget.property.locality}, ${widget.property.city}',
              style: const TextStyle(fontSize: 12, color: AppTheme.creamMuted),
            ),
          ],
        ),
        actions: [
          _InquiryBellButton(
            count: newInquiries.length,
            onTap: () => _openInquiriesInbox(context),
          ),
          const LanguageSelectorButton(),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.tr('property_settings'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PropertySettingsScreen(
                  owner: widget.owner,
                  property: widget.property,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'add_property') {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PropertySetupWizardScreen(
                      owner: widget.owner,
                      isAdditionalProperty: true,
                    ),
                  ),
                );
              } else if (value.startsWith('switch:')) {
                final targetPropId = value.substring('switch:'.length);
                await firestore.switchActiveProperty(
                  widget.owner.id,
                  targetPropId,
                );
              } else if (value == 'logout') {
                await context.read<AuthStateProvider>().signOut();
              }
            },
            itemBuilder: (_) => [
              if (widget.allProperties.length > 1) ...[
                for (final prop in widget.allProperties)
                  PopupMenuItem(
                    value: 'switch:${prop.id}',
                    child: Row(
                      children: [
                        Icon(
                          prop.id == widget.property.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            prop.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
              ],
              const PopupMenuItem(
                value: 'add_property',
                child: Text('+ Add Another Property'),
              ),
              PopupMenuItem(
                value: 'logout',
                child: Text(l10n.logout),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<Room>>(
        stream: _roomsStream,
        builder: (context, roomsSnap) {
          final rooms = roomsSnap.data ?? const [];
          _latestRooms = rooms;

          if (roomsSnap.hasData) {
            ownerProvider.ensureCurrentMonthBilling(
              property: widget.property,
              rooms: rooms,
              billingMonth: currentMonth,
            );
          }

          return StreamBuilder<List<MonthlyBill>>(
            stream: _billsStream,
            builder: (context, billsSnap) {
              final tenancyByRoom = <String, Tenancy>{
                for (final t in _activeTenancies)
                  if (t.propertyId == widget.property.id) t.roomId: t,
              };
              final allBills = billsSnap.data ?? const [];
              final existingRoomIds = {for (final r in rooms) r.id};
              final nonOrphanBills = roomsSnap.hasData
                  ? allBills
                      .where((b) => existingRoomIds.contains(b.roomId))
                      .toList()
                  : allBills;

              // Auto-remove any legacy/premature bill created before Deposit + Official Move-In
              final cleanBills = <MonthlyBill>[];
              for (final b in nonOrphanBills) {
                final roomTenancy = tenancyByRoom[b.roomId];
                if (BillingService.isPrematureFirstCycleBill(b, roomTenancy)) {
                  if (_cleanedPrematureBillIds.add(b.id)) {
                    Future.microtask(() async {
                      try {
                        await firestore.deleteBill(b);
                      } catch (_) {
                        _cleanedPrematureBillIds.remove(b.id);
                      }
                    });
                  }
                  continue;
                }
                cleanBills.add(b);
              }
              final orphanedBills = roomsSnap.hasData
                  ? allBills
                      .where((b) => !existingRoomIds.contains(b.roomId))
                      .toList()
                  : const <MonthlyBill>[];

              final billsByRoomList = <String, List<MonthlyBill>>{};
              for (final b in cleanBills) {
                billsByRoomList.putIfAbsent(b.roomId, () => []).add(b);
              }
              final billsByRoom = <String, MonthlyBill>{};
              for (final room in rooms) {
                final roomBills = billsByRoomList[room.id] ?? const [];
                if (roomBills.isEmpty) continue;
                final picked = BillingService.selectActiveBillForTenancy(
                  tenancyByRoom[room.id],
                  roomBills,
                );
                if (picked != null) {
                  billsByRoom[room.id] = picked;
                }
              }

              final monthBills = cleanBills
                  .where((b) => b.billingMonth == currentMonth)
                  .toList();
              final monthBillIds = {for (final b in monthBills) b.id};
              final bills = <MonthlyBill>[
                ...monthBills,
                for (final b in billsByRoom.values)
                  if (!monthBillIds.contains(b.id) && b.balancePending > 0.01)
                    b,
              ];

              final totalCollected =
                  bills.fold<double>(0, (sum, b) => sum + b.amountPaid);
              final totalPending =
                  bills.fold<double>(0, (sum, b) => sum + b.balancePending);
              final totalExpected = totalCollected + totalPending;
              final collectionRate = totalExpected > 0
                  ? (totalCollected / totalExpected).clamp(0.0, 1.0)
                  : 0.0;
              final vacantCount =
                  rooms.where((r) => r.status == RoomStatus.vacant).length;
              final occupiedCount = rooms.length - vacantCount;

              final filteredRooms = _selectedCategory == null
                  ? rooms
                  : rooms
                      .where((r) => r.category == _selectedCategory)
                      .toList();

              return RefreshIndicator(
                onRefresh: () => ownerProvider.ensureCurrentMonthBilling(
                  property: widget.property,
                  rooms: rooms,
                  billingMonth: currentMonth,
                ),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    _OwnerCollectionHero(
                      propertyName: widget.property.name,
                      billingMonthLabel:
                          AppDateUtils.formatBillingMonth(currentMonth),
                      collected: totalCollected,
                      pending: totalPending,
                      collectionRate: collectionRate,
                      occupied: occupiedCount,
                      totalUnits: rooms.length,
                    ),
                    const SizedBox(height: 14),
                    if (_inquiriesError != null) ...[
                      Card(
                        color: AppTheme.dangerBg,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'Unable to check visit requests: $_inquiriesError',
                            style: const TextStyle(color: AppTheme.dangerInk),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (newInquiries.isNotEmpty) ...[
                      _VisitInquiryAlertCard(
                        inquiries: newInquiries,
                        onOpenInbox: () => _openInquiriesInbox(context),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (pendingDeposits.isNotEmpty) ...[
                      _buildDepositApprovalCard(pendingDeposits),
                      const SizedBox(height: 14),
                    ],
                    if (awaitingMoveIn.isNotEmpty) ...[
                      _buildAwaitingMoveInCard(awaitingMoveIn, rooms),
                      const SizedBox(height: 14),
                    ],
                    if (widget.property.hasActiveBroadcast) ...[
                      BroadcastAlertBanner(
                        title: widget.property.activeBroadcastTitle ??
                            'Owner Notice',
                        message: widget.property.activeBroadcastMessage!,
                        sentAt: widget.property.activeBroadcastAt,
                        onClear: () =>
                            firestore.clearBroadcastAlert(widget.property.id),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _SummaryCardsGrid(
                      collected: totalCollected,
                      pending: totalPending,
                      occupied: occupiedCount,
                      vacant: vacantCount,
                      l10n: l10n,
                      onTapCollected: () =>
                          _showCollectedDetailsSheet(context, rooms, bills),
                      onTapPending: () => _showPendingDetailsSheet(
                        context,
                        rooms,
                        bills,
                        orphanedBills: orphanedBills,
                      ),
                      onTapOccupied: () => _showUnitsListSheet(
                        context,
                        title: '${l10n.occupiedUnits} ($occupiedCount)',
                        units: rooms.where((r) => !r.isVacant).toList(),
                      ),
                      onTapVacant: () => _showUnitsListSheet(
                        context,
                        title: '${l10n.vacantUnits} ($vacantCount)',
                        units: rooms.where((r) => r.isVacant).toList(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Quick Operations',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _QuickActionsBar(
                      property: widget.property,
                      rooms: rooms,
                      owner: widget.owner,
                      newInquiriesCount: newInquiries.length,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Units & Rooms (${filteredRooms.length})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _showAddRoomDialog(context),
                          icon: const Icon(Icons.add_circle_outline, size: 18),
                          label: const Text('Add Unit'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _CategoryFilterChips(
                      selected: _selectedCategory,
                      onSelected: (cat) =>
                          setState(() => _selectedCategory = cat),
                    ),
                    const SizedBox(height: 14),
                    if (roomsSnap.hasError)
                      EmptyStateWidget(
                        icon: Icons.error_outline_rounded,
                        title: 'Unable to Load Rooms',
                        subtitle: '${roomsSnap.error}',
                        actionLabel: 'Retry',
                        onAction: () => setState(_initStreams),
                      )
                    else if (roomsSnap.connectionState ==
                            ConnectionState.waiting &&
                        !roomsSnap.hasData)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (filteredRooms.isEmpty)
                      EmptyStateWidget(
                        icon: Icons.meeting_room_outlined,
                        title: 'No Units Found',
                        subtitle:
                            'No rooms match the selected category filter.',
                        actionLabel: 'Add Unit',
                        onAction: () => _showAddRoomDialog(context),
                      )
                    else ...[
                      if (billsSnap.hasError)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Card(
                            color: AppTheme.dangerBg,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                'Error loading monthly bills: ${billsSnap.error}',
                                style: const TextStyle(color: AppTheme.dangerInk),
                              ),
                            ),
                          ),
                        ),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.72,
                        ),
                        itemCount: filteredRooms.length,
                        itemBuilder: (context, idx) {
                          final room = filteredRooms[idx];
                          final bill = billsByRoom[room.id];
                          final tenancy = tenancyByRoom[room.id];
                          final isBeforeFirstRent = tenancy != null &&
                              !tenancy.hasFirstRentUnlocked() &&
                              bill == null;
                          final liveStatus = isBeforeFirstRent
                              ? (tenancy.depositStatus ==
                                      DepositPaymentStatus.pendingApproval
                                  ? RoomStatus.pendingApproval
                                  : (tenancy.isDepositPaid
                                      ? RoomStatus.paid
                                      : RoomStatus.due))
                              : BillingService.computeEffectiveRoomStatus(
                                  room,
                                  bill,
                                );
                          final overdueDays =
                              isBeforeFirstRent ? 0 : (bill?.overdueDays() ?? 0);
                          final roomRequests = _inquiries
                              .where((i) =>
                                  i.roomId == room.id &&
                                  (i.status == InquiryStatus.newInquiry ||
                                      i.status == InquiryStatus.contacted))
                              .toList();

                          return _RoomGridCard(
                            room: room,
                            bill: bill,
                            tenancy: tenancy,
                            liveStatus: liveStatus,
                            overdueDays: overdueDays,
                            roomRequests: roomRequests,
                            onDelete: room.isVacant
                                ? () => _confirmAndDeleteRoom(context, room)
                                : null,
                            onTap: () {
                              if (room.isVacant) {
                                if (roomRequests.isNotEmpty) {
                                  _showRoomRequestsSheet(
                                    context,
                                    room,
                                    roomRequests,
                                  );
                                } else {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => AddTenantScreen(
                                        property: widget.property,
                                        room: room,
                                      ),
                                    ),
                                  );
                                }
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => RoomDetailScreen(
                                      property: widget.property,
                                      room: room,
                                    ),
                                  ),
                                );
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddRoomDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Room'),
      ),
    );
  }

  void _showPendingDetailsSheet(
    BuildContext context,
    List<Room> rooms,
    List<MonthlyBill> bills, {
    List<MonthlyBill> orphanedBills = const [],
  }) {
    final pendingBills =
        bills.where((b) => b.balancePending > 0.01).toList()
          ..sort((a, b) => a.roomNumber.compareTo(b.roomNumber));
    final roomsById = {for (final r in rooms) r.id: r};

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pending / Overdue Breakdown (${AppDateUtils.formatBillingMonth(_currentMonth)})',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Total Pending: ${CurrencyFormatter.format(pendingBills.fold<double>(0, (s, b) => s + b.balancePending))}',
                style: const TextStyle(
                  color: AppTheme.overdueRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (orphanedBills.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.warningBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.warningBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Found ${orphanedBills.length} leftover bill(s) from previously deleted room(s).',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.warningInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final firestore = context.read<FirestoreService>();
                          final messenger = ScaffoldMessenger.of(context);
                          final count =
                              await firestore.clearOrphanedBillsForProperty(
                            propertyId: widget.property.id,
                            ownerId: widget.property.ownerId,
                            activeRoomIds: {for (final r in rooms) r.id},
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Cleared $count deleted-room bill(s).',
                              ),
                            ),
                          );
                        },
                        child: const Text('Clear Now'),
                      ),
                    ],
                  ),
                ),
              ],
              const Divider(height: 20),
              Expanded(
                child: pendingBills.isEmpty
                    ? const Center(
                        child: Text('All current month bills are paid!'),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: pendingBills.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final bill = pendingBills[idx];
                          final room = roomsById[bill.roomId];
                          final overdue = bill.overdueDays();
                          final statusText = overdue > 0
                              ? 'Overdue by $overdue Days'
                              : (bill.status == BillStatus.pendingApproval
                                  ? 'Pending Owner Approval'
                                  : (bill.lightBillStatus ==
                                          LightBillStatus.awaitingReading
                                      ? 'Awaiting Meter Reading (Due ${AppDateUtils.formatDate(bill.effectiveDueDate)})'
                                      : 'Due on ${AppDateUtils.formatDate(bill.effectiveDueDate)}'));

                          return Card(
                            child: ListTile(
                              onTap: room == null
                                  ? null
                                  : () {
                                      Navigator.of(ctx).pop();
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => RoomDetailScreen(
                                            property: widget.property,
                                            room: room,
                                          ),
                                        ),
                                      );
                                    },
                              title: Text(
                                '${bill.roomNumber} (${bill.roomCategory.value}) • ${bill.tenantName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 3),
                                  Text(
                                    'Base Rent: ${CurrencyFormatter.format(bill.baseRent)}'
                                    '${bill.carryForwardAmount > 0 ? ' + Carry Fwd: ${CurrencyFormatter.format(bill.carryForwardAmount)}' : ''}'
                                    '${bill.lightBillStatus == LightBillStatus.ready ? ' + Light: ${CurrencyFormatter.format(bill.lightBillAmount)}' : ''}'
                                    '${bill.amountPaid > 0 ? ' - Paid: ${CurrencyFormatter.format(bill.amountPaid)}' : ''}',
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    statusText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: overdue > 0
                                          ? AppTheme.overdueRed
                                          : AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        CurrencyFormatter.format(
                                            bill.balancePending),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.overdueRed,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right, size: 18),
                                    ],
                                  ),
                                  if (room == null || room.isVacant)
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: AppTheme.overdueRed,
                                        size: 20,
                                      ),
                                      tooltip: 'Clear Mistaken Bill',
                                      onPressed: () async {
                                        final firestore =
                                            context.read<FirestoreService>();
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        await firestore.deleteBill(bill);
                                        if (ctx.mounted) Navigator.of(ctx).pop();
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Cleared pending bill for ${bill.roomNumber}.',
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCollectedDetailsSheet(
    BuildContext context,
    List<Room> rooms,
    List<MonthlyBill> bills,
  ) {
    final paidBills = bills.where((b) => b.amountPaid > 0).toList()
      ..sort((a, b) => a.roomNumber.compareTo(b.roomNumber));
    final roomsById = {for (final r in rooms) r.id: r};

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Collected Breakdown (${AppDateUtils.formatBillingMonth(_currentMonth)})',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Total Collected: ${CurrencyFormatter.format(paidBills.fold<double>(0, (s, b) => s + b.amountPaid))}',
                style: const TextStyle(
                  color: AppTheme.paidGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Divider(height: 20),
              Expanded(
                child: paidBills.isEmpty
                    ? const Center(
                        child: Text('No payments verified for this month yet.'),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: paidBills.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final bill = paidBills[idx];
                          final room = roomsById[bill.roomId];
                          return Card(
                            child: ListTile(
                              onTap: room == null
                                  ? null
                                  : () {
                                      Navigator.of(ctx).pop();
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => RoomDetailScreen(
                                            property: widget.property,
                                            room: room,
                                          ),
                                        ),
                                      );
                                    },
                              title: Text(
                                '${bill.roomNumber} • ${bill.tenantName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${bill.paymentMode?.label ?? 'Verified'} • ${AppDateUtils.formatDate(bill.verifiedAt ?? bill.paidAt)}',
                              ),
                              trailing: Text(
                                CurrencyFormatter.format(bill.amountPaid),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.paidGreen,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUnitsListSheet(
    BuildContext context, {
    required String title,
    required List<Room> units,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const Divider(height: 20),
              Expanded(
                child: units.isEmpty
                    ? const Center(child: Text('No units in this category.'))
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: units.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final room = units[idx];
                          return Card(
                            child: ListTile(
                              title: Text(
                                '${room.roomNumber} (${room.category.value})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                room.isVacant
                                    ? 'Vacant • Rent ${CurrencyFormatter.format(room.monthlyRent)}/mo'
                                    : '${room.currentTenantName ?? 'Occupied'} • Rent ${CurrencyFormatter.format(room.monthlyRent)}/mo',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => room.isVacant
                                        ? AddTenantScreen(
                                            property: widget.property,
                                            room: room,
                                          )
                                        : RoomDetailScreen(
                                            property: widget.property,
                                            room: room,
                                          ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmAndDeleteRoom(BuildContext context, Room room) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${room.roomNumber}?',
      message:
          'Remove ${room.category.value} "${room.roomNumber}" from ${widget.property.name} and clear any associated bills & pending fees? This cannot be undone.',
      confirmLabel: 'Delete & Clear Bills',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await firestore.deleteRoom(room);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Deleted ${room.roomNumber} and cleared its bills.'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not delete room: $e')),
      );
    }
  }

  Future<void> _showAddRoomDialog(BuildContext context) async {
    final numCtrl = TextEditingController();
    final rentCtrl = TextEditingController();
    final depositCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    var category = RoomCategory.oneBhk;
    var frontage = ShopFrontage.mainRoadFacing;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add New Room / Shop'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<RoomCategory>(
                  value: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: RoomCategory.values
                      .map((c) => DropdownMenuItem(value: c, child: Text(c.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => category = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: numCtrl,
                  decoration: const InputDecoration(labelText: 'Room / Shop No.'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rentCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Monthly Rent (₹)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: depositCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Security Deposit (₹)'),
                ),
                if (category == RoomCategory.shop) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: areaCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Carpet Area (sq. ft.)'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ShopFrontage>(
                    value: frontage,
                    decoration: const InputDecoration(labelText: 'Frontage'),
                    items: ShopFrontage.values
                        .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => frontage = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final rent = double.tryParse(rentCtrl.text.trim()) ?? 0;
                final deposit = double.tryParse(depositCtrl.text.trim()) ?? 0;
                if (numCtrl.text.trim().isEmpty || rent <= 0) return;

                await context.read<FirestoreService>().addRoom(
                      property: widget.property,
                      draft: RoomSetupDraft(
                        roomNumber: numCtrl.text.trim(),
                        category: category,
                        monthlyRent: rent,
                        securityDeposit: deposit,
                        carpetAreaSqFt: category == RoomCategory.shop
                            ? double.tryParse(areaCtrl.text.trim())
                            : null,
                        shopFrontage:
                            category == RoomCategory.shop ? frontage : null,
                      ),
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showRoomRequestsSheet(
    BuildContext context,
    Room room,
    List<Inquiry> requests,
  ) {
    final firestore = context.read<FirestoreService>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Requests for ${room.roomNumber} (${requests.length})',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Review interested tenants or onboard one directly into ${room.roomNumber}.',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.48,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: requests.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final inq = requests[idx];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  inq.seekerName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              StatusBadge(
                                label: inq.status.label,
                                color: inq.status == InquiryStatus.newInquiry
                                    ? AppTheme.overdueRed
                                    : AppTheme.noticeBlue,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mobile: ${inq.seekerPhone} • ${AppDateUtils.formatDateTime(inq.createdAt)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          if (inq.preferredMoveInDate != null)
                            Text(
                              'Preferred Move-In: ${AppDateUtils.formatDate(inq.preferredMoveInDate)}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          if (inq.message != null && inq.message!.isNotEmpty)
                            Text(
                              'Message: ${inq.message}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.call_outlined, size: 17),
                                label: const Text('Call'),
                                onPressed: () async {
                                  final uri = Uri.parse('tel:${inq.seekerPhone}');
                                  await launchUrl(uri);
                                },
                              ),
                              if (inq.status == InquiryStatus.newInquiry)
                                OutlinedButton(
                                  onPressed: () async {
                                    await firestore.updateInquiryStatus(
                                      inq.id,
                                      InquiryStatus.contacted,
                                    );
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                  },
                                  child: const Text('Mark Contacted'),
                                ),
                              FilledButton.icon(
                                icon: const Icon(Icons.person_add_alt_1, size: 18),
                                label: const Text('Onboard'),
                                onPressed: () {
                                  Navigator.of(ctx).pop();
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => AddTenantScreen(
                                        property: widget.property,
                                        room: room,
                                        fromInquiry: inq,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Onboard a Different Tenant'),
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AddTenantScreen(
                      property: widget.property,
                      room: room,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerCollectionHero extends StatelessWidget {
  const _OwnerCollectionHero({
    required this.propertyName,
    required this.billingMonthLabel,
    required this.collected,
    required this.pending,
    required this.collectionRate,
    required this.occupied,
    required this.totalUnits,
  });

  final String propertyName;
  final String billingMonthLabel;
  final double collected;
  final double pending;
  final double collectionRate;
  final int occupied;
  final int totalUnits;

  @override
  Widget build(BuildContext context) {
    final pct = (collectionRate * 100).round();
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
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.creamWhite.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppTheme.creamHighlight.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 13,
                      color: AppTheme.creamHighlight,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      billingMonthLabel,
                      style: const TextStyle(
                        color: AppTheme.creamWhite,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.creamWhite.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$occupied / $totalUnits Occupied',
                  style: const TextStyle(
                    color: AppTheme.creamWhite,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly Collection ($pct%)',
                      style: const TextStyle(
                        color: AppTheme.creamMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      CurrencyFormatter.format(collected),
                      style: const TextStyle(
                        color: AppTheme.creamWhite,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Remaining Due',
                    style: TextStyle(
                      color: AppTheme.creamMuted,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    CurrencyFormatter.format(pending),
                    style: TextStyle(
                      color: pending > 0
                          ? AppTheme.creamHighlight
                          : const Color(0xFFA7F3D0),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: collectionRate,
              minHeight: 7,
              backgroundColor: AppTheme.creamWhite.withValues(alpha: 0.16),
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppTheme.creamHighlight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCardsGrid extends StatelessWidget {
  const _SummaryCardsGrid({
    required this.collected,
    required this.pending,
    required this.occupied,
    required this.vacant,
    required this.l10n,
    required this.onTapCollected,
    required this.onTapPending,
    required this.onTapOccupied,
    required this.onTapVacant,
  });

  final double collected;
  final double pending;
  final int occupied;
  final int vacant;
  final AppLocalizations l10n;
  final VoidCallback onTapCollected;
  final VoidCallback onTapPending;
  final VoidCallback onTapOccupied;
  final VoidCallback onTapVacant;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.95,
      children: [
        _MetricCard(
          label: l10n.totalCollected,
          value: CurrencyFormatter.format(collected),
          color: AppTheme.paidGreen,
          icon: Icons.payments_outlined,
          onTap: onTapCollected,
        ),
        _MetricCard(
          label: l10n.totalPending,
          value: CurrencyFormatter.format(pending),
          color: AppTheme.overdueRed,
          icon: Icons.pending_actions_rounded,
          onTap: onTapPending,
        ),
        _MetricCard(
          label: l10n.occupiedUnits,
          value: '$occupied',
          color: AppTheme.primaryIndigo,
          icon: Icons.people_outline,
          onTap: onTapOccupied,
        ),
        _MetricCard(
          label: l10n.vacantUnits,
          value: '$vacant',
          color: AppTheme.vacantGrey,
          icon: Icons.door_front_door_outlined,
          onTap: onTapVacant,
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: color, width: 4)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: color.withValues(alpha: 0.7),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionsBar extends StatelessWidget {
  const _QuickActionsBar({
    required this.property,
    required this.rooms,
    required this.owner,
    this.newInquiriesCount = 0,
  });

  final Property property;
  final List<Room> rooms;
  final User owner;
  final int newInquiriesCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _QuickChip(
            icon: Icons.campaign_rounded,
            label: l10n.broadcastAlert,
            color: AppTheme.pendingYellow,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BroadcastAlertScreen(property: property),
              ),
            ),
          ),
          _QuickChip(
            icon: Icons.gavel_rounded,
            label: l10n.houseRules,
            color: AppTheme.primaryIndigo,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => HouseRulesManagerScreen(property: property),
              ),
            ),
          ),
          _QuickChip(
            icon: Icons.schedule_send_rounded,
            label: l10n.tr('partial_requests'),
            color: AppTheme.primaryBright,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PartialRequestsScreen(property: property),
              ),
            ),
          ),
          _QuickChip(
            icon: Icons.mark_chat_unread_rounded,
            label: l10n.tr('inquiries_inbox'),
            color: AppTheme.secondaryTeal,
            badgeCount: newInquiriesCount,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => InquiriesInboxScreen(
                  property: property,
                  rooms: rooms,
                ),
              ),
            ),
          ),
          _QuickChip(
            icon: Icons.build_circle_rounded,
            label: l10n.tr('issues_complaints'),
            color: AppTheme.overdueRed,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => IssuesManagerScreen(property: property),
              ),
            ),
          ),
          _QuickChip(
            icon: Icons.table_chart_rounded,
            label: l10n.tr('reports_archive'),
            color: AppTheme.paidGreen,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReportsArchiveScreen(
                  property: property,
                  rooms: rooms,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.creamSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: badgeCount > 0 ? color : AppTheme.borderLight,
              width: badgeCount > 0 ? 1.4 : 1,
            ),
            boxShadow: AppTheme.softShadow(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.overdueRed,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: AppTheme.creamWhite,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InquiryBellButton extends StatelessWidget {
  const _InquiryBellButton({
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        IconButton(
          icon: Icon(
            count > 0
                ? Icons.notifications_active_rounded
                : Icons.notifications_outlined,
            color: count > 0 ? AppTheme.creamHighlight : AppTheme.creamWhite,
          ),
          tooltip: 'Visit Requests & Inbox',
          onPressed: onTap,
        ),
        if (count > 0)
          Positioned(
            top: 8,
            right: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                decoration: BoxDecoration(
                  color: AppTheme.overdueRed,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.primaryIndigo, width: 1.5),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.creamWhite,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VisitInquiryAlertCard extends StatelessWidget {
  const _VisitInquiryAlertCard({
    required this.inquiries,
    required this.onOpenInbox,
  });

  final List<Inquiry> inquiries;
  final VoidCallback onOpenInbox;

  @override
  Widget build(BuildContext context) {
    final latest = inquiries.first;
    final count = inquiries.length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenInbox,
        child: Container(
          decoration: const BoxDecoration(
            color: AppTheme.infoBg,
            border: Border(
              left: BorderSide(color: AppTheme.secondaryTeal, width: 5),
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.secondaryTeal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.mark_chat_unread_rounded,
                  color: AppTheme.secondaryTeal,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? '1 New Visit Request'
                          : '$count New Visit Requests',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${latest.seekerName} (${latest.seekerPhone}) • ${latest.roomNumber} (${latest.propertyName})',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textMuted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.secondaryTeal,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: onOpenInbox,
                child: const Text('View'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryFilterChips extends StatelessWidget {
  const _CategoryFilterChips({
    required this.selected,
    required this.onSelected,
  });

  final RoomCategory? selected;
  final ValueChanged<RoomCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPill(
            label: 'All Units',
            selected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final cat in RoomCategory.values)
            _FilterPill(
              label: cat.value,
              selected: selected == cat,
              onTap: () => onSelected(cat),
            ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primaryIndigo : AppTheme.creamSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppTheme.primaryIndigo : AppTheme.borderLight,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? AppTheme.creamWhite : AppTheme.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomGridCard extends StatelessWidget {
  const _RoomGridCard({
    required this.room,
    required this.bill,
    this.tenancy,
    required this.liveStatus,
    required this.overdueDays,
    required this.onTap,
    this.roomRequests = const [],
    this.onDelete,
  });

  final Room room;
  final MonthlyBill? bill;
  final Tenancy? tenancy;
  final RoomStatus liveStatus;
  final int overdueDays;
  final VoidCallback onTap;
  final List<Inquiry> roomRequests;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final accentColor = AppTheme.colorForRoomStatus(liveStatus);
    final tenantName = room.currentTenantName?.trim() ?? '';
    final initial =
        tenantName.isNotEmpty ? tenantName[0].toUpperCase() : '+';

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.creamSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.45), width: 1.3),
        boxShadow: AppTheme.softShadow(accentColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 5,
                  width: double.infinity,
                  color: accentColor,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                room.roomNumber,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.creamSubtle,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                room.category.value,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            if (onDelete != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppTheme.overdueRed,
                                ),
                                padding: const EdgeInsets.only(left: 4),
                                constraints: const BoxConstraints(),
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Delete Vacant Room',
                                onPressed: onDelete,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (!room.isVacant &&
                            tenancy != null &&
                            !tenancy!.hasFirstRentUnlocked() &&
                            bill == null) ...[
                          if (tenancy!.isWaitingForMoveIn) ...[
                            const StatusBadge(
                              label: 'Awaiting Move-In',
                              color: AppTheme.noticeBlue,
                              icon: Icons.luggage_rounded,
                            ),
                            const SizedBox(height: 4),
                            const StatusBadge(
                              label: 'Deposit Paid ✓',
                              color: AppTheme.paidGreen,
                              icon: Icons.shield_outlined,
                            ),
                          ] else
                            StatusBadge(
                              label: tenancy!.isDepositPaid
                                  ? 'Deposit Paid ✓'
                                  : (tenancy!.depositStatus ==
                                          DepositPaymentStatus.pendingApproval
                                      ? 'Verify Deposit'
                                      : 'Deposit Unpaid'),
                              color: tenancy!.isDepositPaid
                                  ? AppTheme.paidGreen
                                  : (tenancy!.depositStatus ==
                                          DepositPaymentStatus.pendingApproval
                                      ? AppTheme.pendingYellow
                                      : AppTheme.overdueRed),
                              icon: Icons.shield_outlined,
                            ),
                        ] else ...[
                          StatusBadge.fromRoomStatus(
                            liveStatus,
                            overdueDays: overdueDays,
                          ),
                          if (!room.isVacant &&
                              tenancy != null &&
                              tenancy!.agreedSecurityDeposit > 0) ...[
                            const SizedBox(height: 4),
                            StatusBadge(
                              label: tenancy!.isDepositPaid
                                  ? 'Deposit Paid ✓'
                                  : (tenancy!.depositStatus ==
                                          DepositPaymentStatus.pendingApproval
                                      ? 'Verify Deposit'
                                      : 'Deposit Due'),
                              color: tenancy!.isDepositPaid
                                  ? AppTheme.paidGreen
                                  : (tenancy!.depositStatus ==
                                          DepositPaymentStatus.pendingApproval
                                      ? AppTheme.pendingYellow
                                      : AppTheme.overdueRed),
                            ),
                          ],
                        ],
                        if (roomRequests.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          StatusBadge(
                            label: roomRequests.length == 1
                                ? '1 Tenant Request'
                                : '${roomRequests.length} Requests',
                            color: AppTheme.secondaryTeal,
                            icon: Icons.mark_chat_unread_rounded,
                          ),
                        ],
                        if (liveStatus == RoomStatus.noticeGiven &&
                            room.expectedVacateDate != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            'Vacating on ${AppDateUtils.formatDate(room.expectedVacateDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.noticeBlue,
                            ),
                          ),
                        ],
                        if (room.isAgreementExpiringSoon &&
                            room.agreementExpiryDate != null) ...[
                          const SizedBox(height: 5),
                          AgreementExpiryBadge(
                            expiryDate: room.agreementExpiryDate!,
                          ),
                        ],
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.creamSubtle.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.borderLight),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: room.isVacant
                                    ? AppTheme.vacantGrey
                                        .withValues(alpha: 0.14)
                                    : AppTheme.primaryIndigo
                                        .withValues(alpha: 0.14),
                                child: Text(
                                  initial,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: room.isVacant
                                        ? AppTheme.vacantGrey
                                        : AppTheme.primaryIndigo,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      room.isVacant
                                          ? (roomRequests.isNotEmpty
                                              ? '${roomRequests.first.seekerName} wants this'
                                              : 'Tap to Add')
                                          : tenantName.isNotEmpty
                                              ? tenantName
                                              : 'Occupied',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: room.isVacant
                                            ? AppTheme.textMuted
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      bill != null && !room.isVacant
                                          ? (bill!.isPaid && tenancy != null
                                              ? 'Next: ${AppDateUtils.formatDate(tenancy!.nextRentUnlockDate())}'
                                              : 'Bill ${CurrencyFormatter.format(bill!.totalPayable)}')
                                          : (!room.isVacant &&
                                                  tenancy != null &&
                                                  !tenancy!
                                                      .hasFirstRentUnlocked()
                                              ? (tenancy!.isWaitingForMoveIn
                                                  ? 'Tap: Confirm Move-In'
                                                  : (tenancy!.isDepositPaid
                                                      ? 'Starts: ${AppDateUtils.formatDate(tenancy!.firstRentEligibleDate)}'
                                                      : 'Pay Deposit First'))
                                              : 'Rent ${CurrencyFormatter.format(room.monthlyRent)}'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryIndigo,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
