import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/models.dart';
import '../../../widgets/app_hero_header.dart';
import '../../../widgets/loading_overlay.dart';
import '../../auth/providers/auth_provider.dart';

class HouseRulesSignoffScreen extends StatefulWidget {
  const HouseRulesSignoffScreen({
    super.key,
    required this.user,
    required this.tenancy,
  });

  final User user;
  final Tenancy tenancy;

  @override
  State<HouseRulesSignoffScreen> createState() =>
      _HouseRulesSignoffScreenState();
}

class _HouseRulesSignoffScreenState extends State<HouseRulesSignoffScreen> {
  bool _isSaving = false;

  Future<void> _acceptRules() async {
    setState(() => _isSaving = true);
    try {
      await context
          .read<FirestoreService>()
          .acceptHouseRules(widget.tenancy.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to accept rules: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final firestore = context.read<FirestoreService>();

    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Recording digital sign-off...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.houseRules),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthStateProvider>().signOut(),
            ),
          ],
        ),
        body: StreamBuilder<List<PropertyRule>>(
          stream: firestore.watchPropertyRules(widget.tenancy.propertyId),
          builder: (context, snapshot) {
            final rules = (snapshot.data ?? const [])
                .where((r) => r.appliesToCategory(widget.tenancy.roomCategory))
                .toList();

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: AppHeroCard(
                    eyebrow:
                        'UNIT ${widget.tenancy.roomNumber} · ${widget.tenancy.roomCategory.value}',
                    title: 'Welcome, ${widget.tenancy.tenantName}!',
                    subtitle:
                        'Please review and digitally accept the building rules before accessing your rent dashboard.',
                    trailing: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.creamWhite.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppTheme.creamHighlight.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Icon(
                        Icons.gavel_rounded,
                        color: AppTheme.creamWhite,
                        size: 24,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : rules.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  'Standard rental terms apply: timely rent payment, property care, and 1-month prior notice before vacating.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppTheme.textMuted,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: rules.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, idx) {
                                final rule = rules[idx];
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        CircleAvatar(
                                          radius: 15,
                                          backgroundColor: AppTheme
                                              .primaryIndigo
                                              .withValues(alpha: 0.12),
                                          child: Text(
                                            '${idx + 1}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.primaryIndigo,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                rule.title,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14.5,
                                                  color: AppTheme.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                rule.description,
                                                style: const TextStyle(
                                                  color: AppTheme.textMuted,
                                                  fontSize: 13,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: AppTheme.creamSurface,
                    border: Border(top: BorderSide(color: AppTheme.borderLight)),
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.verified_user_outlined),
                        label: Text(l10n.iAgreeUnderstand),
                        onPressed: _isSaving ? null : _acceptRules,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
