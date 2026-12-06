import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../../backend/utils/currency_formatter.dart';
import '../../../backend/utils/date_utils.dart';
import '../../../backend/models/models.dart';
import '../../widgets/empty_state.dart';

class PartialRequestsScreen extends StatelessWidget {
  const PartialRequestsScreen({super.key, required this.property});

  final Property property;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Advance Partial-Payment Requests')),
      body: StreamBuilder<List<PartialRequest>>(
        stream: firestore.watchPropertyPartialRequests(
          property.id,
          ownerId: property.ownerId,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final requests = snapshot.data ?? const [];
          if (requests.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.schedule_send_outlined,
              title: 'No Partial Payment Requests',
              subtitle:
                  'Requests submitted 5–10+ days before the due date appear here for approval.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, idx) =>
                _PartialRequestCard(request: requests[idx]),
          );
        },
      ),
    );
  }
}

class _PartialRequestCard extends StatelessWidget {
  const _PartialRequestCard({required this.request});

  final PartialRequest request;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final isPending = request.status == PartialRequestStatus.pending;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${request.roomNumber} • ${request.tenantName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
                const Spacer(),
                Chip(
                  label: Text(
                    request.status.value.toUpperCase(),
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Month: ${AppDateUtils.formatBillingMonth(request.billingMonth)} | Orig Due: ${AppDateUtils.formatDate(request.originalDueDate)}',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 6),
            Text(
              'Proposed on Due Date: ${CurrencyFormatter.format(request.proposedPartialAmount)} | Remaining: ${CurrencyFormatter.format(request.remainingBalance)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              'Requested Plan: ${request.requestedExtensionOption.label}',
            ),
            Text('Reason: ${request.reason}'),
            if (request.approvedExtendedDueDate != null)
              Text(
                'Extended Due Date: ${AppDateUtils.formatDate(request.approvedExtendedDueDate)}',
                style: const TextStyle(
                  color: AppTheme.paidGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (isPending) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => firestore.respondToPartialRequest(
                        request: request,
                        approve: false,
                        ownerRemark: 'Declined by owner',
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _showModifyDialog(context, firestore),
                      child: const Text('Modify'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => firestore.respondToPartialRequest(
                        request: request,
                        approve: true,
                      ),
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showModifyDialog(
    BuildContext context,
    FirestoreService firestore,
  ) async {
    var selected = request.requestedExtensionOption;
    final remarkCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Modify Extension & Approve'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ExtensionOption>(
                value: selected,
                decoration:
                    const InputDecoration(labelText: 'Extension Duration'),
                items: ExtensionOption.values
                    .map((o) => DropdownMenuItem(value: o, child: Text(o.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selected = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: remarkCtrl,
                decoration:
                    const InputDecoration(labelText: 'Owner Note (Optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await firestore.respondToPartialRequest(
                  request: request,
                  approve: true,
                  modifiedOption: selected,
                  ownerRemark: remarkCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Approve Modified'),
            ),
          ],
        ),
      ),
    );
  }
}
