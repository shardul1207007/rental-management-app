import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../widgets/app_hero_header.dart';
import '../../../widgets/language_selector.dart';
import '../../../widgets/loading_overlay.dart';
import '../providers/auth_provider.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  UserRole _selectedRole = UserRole.owner;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _onContinue() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = context.read<AuthStateProvider>();
    final langCode = context.read<LocaleProvider>().locale.languageCode;
    await auth.completeRoleRegistration(
      role: _selectedRole,
      fullName: _nameController.text.trim(),
      preferredLanguage: langCode,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStateProvider>();

    return LoadingOverlay(
      isLoading: auth.isBusy,
      message: 'Setting up your account...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.selectRoleTitle),
          actions: [
            const LanguageSelectorButton(),
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: auth.signOut,
              tooltip: l10n.logout,
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const AppHeroCard(
                        eyebrow: 'ACCOUNT SETUP',
                        title: 'Complete Your Profile',
                        subtitle:
                            'Tell us your name and whether you manage buildings or are looking for / living in a rented unit.',
                        trailing: Icon(
                          Icons.waving_hand_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: TextFormField(
                            controller: _nameController,
                            validator: (v) =>
                                AppValidators.validateRequired(v, 'Full Name'),
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              hintText: 'e.g., Rajesh Kulkarni',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        l10n.selectRoleTitle,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _RoleOptionCard(
                        title: l10n.ownerRoleTitle,
                        subtitle: l10n.ownerRoleDesc,
                        tag: 'Property Manager',
                        accentColor: AppTheme.primaryIndigo,
                        icon: Icons.business_rounded,
                        selected: _selectedRole == UserRole.owner,
                        onTap: () =>
                            setState(() => _selectedRole = UserRole.owner),
                      ),
                      const SizedBox(height: 12),
                      _RoleOptionCard(
                        title: l10n.tenantRoleTitle,
                        subtitle: l10n.tenantRoleDesc,
                        tag: 'Tenant / Shop Seeker',
                        accentColor: AppTheme.secondaryTeal,
                        icon: Icons.key_rounded,
                        selected: _selectedRole == UserRole.tenant,
                        onTap: () =>
                            setState(() => _selectedRole = UserRole.tenant),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: auth.isBusy ? null : _onContinue,
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: const Text('Continue'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.accentColor,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String tag;
  final Color accentColor;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color:
              selected ? accentColor.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? accentColor : AppTheme.borderLight,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected ? AppTheme.softShadow(accentColor) : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: selected
                    ? accentColor
                    : accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.white : accentColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textMuted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? accentColor : const Color(0xFF94A3B8),
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}
