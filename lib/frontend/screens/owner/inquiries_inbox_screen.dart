import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/status_badge.dart';
import 'add_tenant_screen.dart';

class InquiriesInboxScreen extends StatelessWidget {
  const InquiriesInboxScreen({
    super.key,
    required this.property,
    required this.rooms,
  });

  final Property property;
  final List<Room> rooms;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Visit Inquiries Inbox')),
      body: StreamBuilder<List<Inquiry>>(
        stream: firestore.watchOwnerInquiries(property.ownerId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmptyStateWidget(
              icon: Icons.error_outline_rounded,
              title: 'Unable to Load Inquiries',
              subtitle: '${snapshot.error}',
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final inquiries = snapshot.data ?? const [];
          if (inquiries.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.mark_chat_unread_outlined,
              title: 'No Inquiries Yet',
              subtitle:
                  'Prospective tenants & shopkeepers requesting visits appear here.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: inquiries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, idx) {
              final inq = inquiries[idx];
              final matchedRoom = rooms.cast<Room?>().firstWhere(
                    (r) => r?.id == inq.roomId,
                    orElse: () => null,
                  );

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  inq.seekerName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${inq.propertyName} • ${inq.roomNumber} (${inq.roomCategory.value})',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.primaryIndigo,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusBadge(
                            label: inq.status.label,
                            color: switch (inq.status) {
                              InquiryStatus.newInquiry => AppTheme.overdueRed,
                              InquiryStatus.contacted => AppTheme.noticeBlue,
                              InquiryStatus.onboarded => AppTheme.paidGreen,
                              InquiryStatus.closed => AppTheme.vacantGrey,
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mobile: ${inq.seekerPhone} • Sent ${AppDateUtils.formatDateTime(inq.createdAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      if (inq.isShopInquiry) ...[
                        const SizedBox(height: 4),
                        Text('Shop Name: ${inq.shopName ?? '-'}'),
                        Text('GSTIN: ${inq.gstNumber ?? '-'}'),
                      ],
                      if (inq.preferredMoveInDate != null)
                        Text(
                          'Preferred Move-In: ${AppDateUtils.formatDate(inq.preferredMoveInDate)}',
                        ),
                      if (inq.message != null && inq.message!.isNotEmpty)
                        Text('Message: ${inq.message}'),
                      const SizedBox(height: 12),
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
                              onPressed: () => firestore.updateInquiryStatus(
                                inq.id,
                                InquiryStatus.contacted,
                              ),
                              child: const Text('Mark Contacted'),
                            ),
                          if (matchedRoom != null &&
                              matchedRoom.isVacant &&
                              inq.status != InquiryStatus.onboarded)
                            FilledButton.icon(
                              icon: const Icon(Icons.person_add_alt_1),
                              label: const Text('Onboard to Room'),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => AddTenantScreen(
                                    property: property,
                                    room: matchedRoom,
                                    fromInquiry: inq,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
