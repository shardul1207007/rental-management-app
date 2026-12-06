import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/empty_state.dart';
import '../../../widgets/language_selector.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/discovery_provider.dart';
import 'unit_listing_detail_screen.dart';

class VacancyFinderScreen extends StatelessWidget {
  const VacancyFinderScreen({
    super.key,
    required this.currentUser,
    this.isEmbeddedBrowse = false,
  });

  final User currentUser;
  final bool isEmbeddedBrowse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();
    final discovery = context.watch<DiscoveryProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.publicFinder),
        actions: [
          const LanguageSelectorButton(),
          if (!isEmbeddedBrowse)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: l10n.logout,
              onPressed: () => context.read<AuthStateProvider>().signOut(),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
            ),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by City, Area/Locality, or Building...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: discovery.setSearchQuery,
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _MarketplaceFilterPill(
                        label: 'All Types',
                        selected: discovery.selectedCategory == null,
                        onTap: () => discovery.setCategory(null),
                      ),
                      for (final cat in RoomCategory.values)
                        _MarketplaceFilterPill(
                          label: cat.value,
                          selected: discovery.selectedCategory == cat,
                          onTap: () => discovery.setCategory(cat),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<AvailabilityFilter>(
                        value: discovery.availability,
                        decoration:
                            const InputDecoration(labelText: 'Availability'),
                        items: AvailabilityFilter.values
                            .map((a) => DropdownMenuItem(
                                value: a, child: Text(a.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) discovery.setAvailability(v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<double?>(
                        value: discovery.maxRent,
                        decoration:
                            const InputDecoration(labelText: 'Max Rent'),
                        items: const [
                          DropdownMenuItem<double?>(
                              value: null, child: Text('Any Budget')),
                          DropdownMenuItem<double?>(
                              value: 6000, child: Text('Up to ₹6,000')),
                          DropdownMenuItem<double?>(
                              value: 10000, child: Text('Up to ₹10,000')),
                          DropdownMenuItem<double?>(
                              value: 18000, child: Text('Up to ₹18,000')),
                          DropdownMenuItem<double?>(
                              value: 30000, child: Text('Up to ₹30,000')),
                        ],
                        onChanged: discovery.setMaxRent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Room>>(
              stream: firestore.watchPublicAvailableRooms(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final filtered =
                    discovery.applyFilters(snapshot.data ?? const []);
                if (filtered.isEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.search_off_rounded,
                    title: 'No Matching Vacancies',
                    subtitle:
                        'Try clearing filters or searching another city/locality.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final room = filtered[idx];
                    return _VacancyListingCard(
                      room: room,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UnitListingDetailScreen(
                            room: room,
                            currentUser: currentUser,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketplaceFilterPill extends StatelessWidget {
  const _MarketplaceFilterPill({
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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primaryIndigo : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppTheme.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _VacancyListingCard extends StatelessWidget {
  const _VacancyListingCard({
    required this.room,
    required this.onTap,
  });

  final Room room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isNotice = room.status == RoomStatus.noticeGiven;
    final accent =
        room.isShop ? AppTheme.secondaryTeal : AppTheme.primaryIndigo;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      room.isShop
                          ? Icons.storefront_rounded
                          : Icons.apartment_rounded,
                      size: 20,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${room.propertyName} • ${room.roomNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 13,
                              color: AppTheme.textMuted,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${room.locality}, ${room.city}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      room.category.value,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              if (room.isShop && room.carpetAreaSqFt != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.square_foot_rounded,
                        size: 15,
                        color: AppTheme.secondaryTeal,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${room.carpetAreaSqFt!.toStringAsFixed(0)} sq. ft. • ${room.shopFrontage?.label ?? ''}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${CurrencyFormatter.format(room.monthlyRent)}/mo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                      Text(
                        'Deposit ${CurrencyFormatter.format(room.securityDeposit)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isNotice
                          ? const Color(0xFFDBEAFE)
                          : const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isNotice && room.expectedVacateDate != null
                          ? 'From ${AppDateUtils.formatDate(room.expectedVacateDate)}'
                          : 'Available Now',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: isNotice
                            ? const Color(0xFF1E40AF)
                            : const Color(0xFF166534),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
