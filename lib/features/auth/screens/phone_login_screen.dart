import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../widgets/app_hero_header.dart';
import '../../../widgets/language_selector.dart';
import '../../../widgets/loading_overlay.dart';
import '../providers/auth_provider.dart';
import 'otp_verification_screen.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _onSendOtp() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = context.read<AuthStateProvider>();
    final ok = await auth.sendOtp(_phoneController.text.trim());
    if (!mounted) return;

    if (ok && auth.verificationId != null && !auth.isSignedIn) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const OtpVerificationScreen(),
        ),
      );
    } else if (!ok && auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStateProvider>();

    return LoadingOverlay(
      isLoading: auth.isBusy,
      message: 'Sending OTP...',
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppHeroCard(
                        eyebrow: '${l10n.appTitle.toUpperCase()} · PROPTECH',
                        title: l10n.loginTitle,
                        subtitle: l10n.loginSubtitle,
                        trailing: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.creamWhite.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppTheme.creamHighlight
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          child: const Icon(
                            Icons.apartment_rounded,
                            size: 30,
                            color: AppTheme.creamWhite,
                          ),
                        ),
                        bottom: const LanguagePillBar(onDark: true),
                      ),
                      const SizedBox(height: 18),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Mobile Verification',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Enter your 10-digit Indian mobile number to receive a one-time passcode.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textMuted,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                validator: AppValidators.validatePhone,
                                decoration: InputDecoration(
                                  labelText: l10n.enterPhone,
                                  hintText: '9876543210 or +919876543210',
                                  prefixIcon:
                                      const Icon(Icons.phone_android_rounded),
                                ),
                              ),
                              const SizedBox(height: 18),
                              ElevatedButton.icon(
                                onPressed: auth.isBusy ? null : _onSendOtp,
                                icon: const Icon(Icons.sms_outlined),
                                label: Text(l10n.sendOtp),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.creamSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.borderLight),
                          boxShadow: AppTheme.softShadow(),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppTheme.infoBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.infoBorder),
                              ),
                              child: const Icon(
                                Icons.verified_user_outlined,
                                color: AppTheme.primaryIndigo,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Tenants pre-added by an owner are automatically matched to their room right after verification.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textMuted,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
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
