import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../backend/constants/enums.dart';
import '../../../backend/services/firestore_service.dart';
import '../../../backend/models/models.dart';
import '../../widgets/empty_state.dart';

class HouseRulesManagerScreen extends StatelessWidget {
  const HouseRulesManagerScreen({super.key, required this.property});

  final Property property;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return Scaffold(
      appBar: AppBar(title: const Text('House Rules & Regulations')),
      body: StreamBuilder<List<PropertyRule>>(
        stream: firestore.watchPropertyRules(property.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final rules = snapshot.data ?? const [];
          if (rules.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.gavel_rounded,
              title: 'No House Rules Added',
              subtitle:
                  'Add rules like gate timings or shop signage rules for tenants to digitally sign.',
              actionLabel: 'Add First Rule',
              onAction: () => _showRuleEditor(context),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rules.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, idx) {
              final rule = rules[idx];
              return Card(
                child: ListTile(
                  title: Text(
                    rule.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(rule.description),
                      const SizedBox(height: 6),
                      Chip(
                        label: Text(rule.targetScope.label),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'edit') {
                        _showRuleEditor(context, existing: rule);
                      } else if (v == 'delete') {
                        firestore.deletePropertyRule(rule.id);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showRuleEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Rule'),
      ),
    );
  }

  Future<void> _showRuleEditor(
    BuildContext context, {
    PropertyRule? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var scope = existing?.targetScope ?? RuleTargetScope.all;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add House Rule' : 'Edit House Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Rule Title',
                    hintText: 'e.g. Main gate closes at 11:00 PM',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Details / Description',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<RuleTargetScope>(
                  value: scope,
                  decoration: const InputDecoration(labelText: 'Applies To'),
                  items: RuleTargetScope.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => scope = v);
                  },
                ),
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
                if (titleCtrl.text.trim().isEmpty) return;
                await context.read<FirestoreService>().savePropertyRule(
                      ruleId: existing?.id,
                      propertyId: property.id,
                      ownerId: property.ownerId,
                      title: titleCtrl.text.trim(),
                      description: descCtrl.text.trim(),
                      targetScope: scope,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
