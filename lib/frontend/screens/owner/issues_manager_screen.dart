import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/network_image_viewer.dart';

class IssuesManagerScreen extends StatelessWidget {
  const IssuesManagerScreen({super.key, required this.property});

  final Property property;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Issues & Maintenance Tickets')),
      body: StreamBuilder<List<IssueNotice>>(
        stream: firestore.watchPropertyIssues(
          property.id,
          ownerId: property.ownerId,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final issues = (snapshot.data ?? const [])
              .where((i) => i.type == IssueNoticeType.issue)
              .toList();

          if (issues.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.build_circle_outlined,
              title: 'No Maintenance Tickets',
              subtitle: 'Complaints raised by tenants will appear here.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: issues.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, idx) {
              final issue = issues[idx];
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
                              '${issue.roomNumber ?? ''} • ${issue.title}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(issue.status.label),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      Text(
                        '${issue.issueCategory?.label ?? 'General'} • ${issue.tenantName ?? ''} • ${AppDateUtils.formatDateTime(issue.createdAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(issue.description),
                      if (issue.photoUrl != null) ...[
                        const SizedBox(height: 8),
                        NetworkImageThumbnail(
                          imageUrl: issue.photoUrl!,
                          caption: issue.title,
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (issue.status == IssueStatus.open)
                            OutlinedButton(
                              onPressed: () => firestore.updateIssueStatus(
                                issue: issue,
                                newStatus: IssueStatus.inProgress,
                              ),
                              child: const Text('Mark In Progress'),
                            ),
                          if (issue.status != IssueStatus.resolved)
                            FilledButton(
                              onPressed: () => firestore.updateIssueStatus(
                                issue: issue,
                                newStatus: IssueStatus.resolved,
                                ownerResponse: 'Resolved by owner',
                              ),
                              child: const Text('Mark Resolved'),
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
