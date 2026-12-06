import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../widgets/loading_overlay.dart';
import '../providers/auth_provider.dart';

class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({super.key});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();

  int _secondsRemaining = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsRemaining = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining <= 1) {
        timer.cancel();
        if (mounted) setState(() => _secondsRemaining = 0);
      } else {
        if (mounted) setState(() => _secondsRemaining--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _onVerify() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = context.read<AuthStateProvider>();
    final ok = await auth.verifyOtp(_otpController.text.trim());
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else if (auth.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.errorMessage!)),
      );
    }
  }

  Future<void> _onResend() async {
    final auth = context.read<AuthStateProvider>();
    final phone = auth.pendingPhone;
    if (phone == null) return;
    final ok = await auth.sendOtp(phone);
    if (ok && mounted) {
      _startCountdown();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP resent successfully')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = context.watch<AuthStateProvider>();

    return LoadingOverlay(
      isLoading: auth.isBusy,
      message: 'Verifying OTP...',
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.verifyOtp)),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                gradient: AppTheme.heroGradient,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(
                                Icons.lock_clock_outlined,
                                color: AppTheme.creamWhite,
                                size: 30,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            l10n.verifyOtp,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.infoBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: AppTheme.infoBorder),
                              ),
                              child: Text(
                                'OTP sent to ${auth.pendingPhone ?? ''}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryIndigo,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          TextFormField(
                            controller: _otpController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 24,
                              letterSpacing: 10,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                            validator: AppValidators.validateOtp,
                            decoration: InputDecoration(
                              labelText: l10n.tr('enter_otp'),
                              hintText: '••••••',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: auth.isBusy ? null : _onVerify,
                            icon: const Icon(Icons.verified_outlined),
                            label: Text(l10n.verifyOtp),
                          ),
                          const SizedBox(height: 12),
                          Center(
                            child: TextButton.icon(
                              onPressed:
                                  _secondsRemaining == 0 && !auth.isBusy
                                      ? _onResend
                                      : null,
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: Text(
                                _secondsRemaining > 0
                                    ? '${l10n.tr('resend_otp')} in ${_secondsRemaining}s'
                                    : l10n.tr('resend_otp'),
                              ),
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
        ),
      ),
    );
  }
}
