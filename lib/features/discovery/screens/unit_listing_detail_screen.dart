import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/enums.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/models.dart';
import '../../../widgets/app_hero_header.dart';
import '../../../widgets/network_image_viewer.dart';
import 'visit_inquiry_sheet.dart';

class UnitListingDetailScreen extends StatelessWidget {
  const UnitListingDetailScreen({
    super.key,
    required this.room,
    required this.currentUser,
  });

  final Room room;
  final User currentUser;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(title: Text('${room.propertyName} — ${room.roomNumber}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (room.photoUrls.isNotEmpty) ...[
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: room.photoUrls.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, idx) => NetworkImageThumbnail(
                  imageUrl: room.photoUrls[idx],
                  width: 210,
                  height: 150,
                  caption: '${room.roomNumber} Photo ${idx + 1}',
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          AppHeroCard(
            eyebrow: room.category.value.toUpperCase(),
            title: '${CurrencyFormatter.format(room.monthlyRent)} / mo',
            subtitle: '${room.propertyName} • ${room.roomNumber}\n${room.locality}, ${room.city}',
            gradient: room.isShop
                ? AppTheme.emeraldGradient
                : AppTheme.heroGradient,
            bottom: Row(
              children: [
                Expanded(
                  child: HeroMetricPill(
                    label: 'Security Deposit',
                    value: CurrencyFormatter.format(room.securityDeposit),
                    icon: Icons.shield_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HeroMetricPill(
                    label: 'Availability',
                    value: room.status == RoomStatus.noticeGiven &&
                            room.expectedVacateDate != null
                        ? AppDateUtils.formatDate(room.expectedVacateDate)
                        : 'Immediate',
                    icon: Icons.event_available_rounded,
                  ),
                ),
              ],
            ),
          ),
          if (room.isShop) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.secondaryTeal.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: AppTheme.secondaryTeal,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Carpet Area: ${room.carpetAreaSqFt?.toStringAsFixed(0) ?? '-'} sq. ft.',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            'Frontage: ${room.shopFrontage?.label ?? '-'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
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
          const SizedBox(height: 14),
          const Text(
            'House Rules & Regulations',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          StreamBuilder<List<PropertyRule>>(
            stream: firestore.watchPropertyRules(room.propertyId),
            builder: (context, snapshot) {
              final rules = (snapshot.data ?? const [])
                  .where((r) => r.appliesToCategory(room.category))
                  .toList();
              if (rules.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Standard building & rental rules apply.'),
                  ),
                );
              }
              return Card(
                child: Column(
                  children: [
                    for (final r in rules)
                      ListTile(
                        leading: const Icon(Icons.check_circle_outline),
                        title: Text(
                          r.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(r.description),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          if (room.showOwnerPhonePublicly && room.ownerPhone.isNotEmpty) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.call),
              label: Text('Call Owner (${room.ownerPhone})'),
              onPressed: () async {
                final uri = Uri.parse('tel:${room.ownerPhone}');
                await launchUrl(uri);
              },
            ),
            const SizedBox(height: 10),
          ],
          StreamBuilder<List<Inquiry>>(
            stream: firestore.watchSeekerInquiries(currentUser.id),
            builder: (context, snapshot) {
              final matching = (snapshot.data ?? const [])
                  .where((i) =>
                      i.roomId == room.id &&
                      i.status != InquiryStatus.closed)
                  .toList();
              final latest = matching.isNotEmpty ? matching.first : null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (latest != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppTheme.paidGreen,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Visit request sent (${latest.status.label}) • ${AppDateUtils.formatDateTime(latest.createdAt)}',
                              style: const TextStyle(
                                color: Color(0xFF166534),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ElevatedButton.icon(
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(
                      latest != null ? 'Send Another Visit Request' : l10n.requestVisit,
                    ),
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => VisitInquirySheet(
                          room: room,
                          currentUser: currentUser,
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
