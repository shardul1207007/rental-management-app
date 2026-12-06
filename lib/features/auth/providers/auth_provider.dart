import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:flutter/foundation.dart';

import '../../../core/constants/enums.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/messaging_service.dart';
import '../../../core/utils/validators.dart';
import '../../../models/user_model.dart';

class AuthStateProvider extends ChangeNotifier {
  AuthStateProvider({
    AuthService? authService,
    MessagingService? messagingService,
  })  : _authService = authService ?? AuthService(),
        _messagingService = messagingService ?? MessagingService() {
    _init();
  }

  final AuthService _authService;
  final MessagingService _messagingService;

  StreamSubscription<fb_auth.User?>? _authSub;
  StreamSubscription<User?>? _userDocSub;

  fb_auth.User? _firebaseUser;
  User? _appUser;
  bool _isInitializing = true;
  bool _isBusy = false;
  String? _errorMessage;
  String? _verificationId;
  int? _resendToken;
  String? _pendingPhone;
  String? _lastPushSyncKey;

  fb_auth.User? get firebaseUser => _firebaseUser;
  User? get appUser => _appUser;
  bool get isInitializing => _isInitializing;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  String? get verificationId => _verificationId;
  String? get pendingPhone => _pendingPhone;
  bool get isSignedIn => _firebaseUser != null;

  void _init() {
    _authSub = _authService.authStateChanges.listen((fbUser) {
      _firebaseUser = fbUser;
      _userDocSub?.cancel();

      if (fbUser == null) {
        _appUser = null;
        _lastPushSyncKey = null;
        _isInitializing = false;
        notifyListeners();
        return;
      }

      _isInitializing = true;
      notifyListeners();

      _userDocSub = _authService.watchUserProfile(fbUser.uid).listen(
        (profile) async {
          _appUser = profile;
          if (profile != null) {
            if (profile.role == UserRole.tenant &&
                profile.activeTenancyId == null) {
              final bound = await _authService.autoBindPreApprovedTenancy(
                tenantUid: profile.id,
                tenantPhone: profile.phoneNumber,
              );
              if (bound != null) {
                await _authService.createOrSyncUser(
                  uid: profile.id,
                  phoneNumber: profile.phoneNumber,
                  role: UserRole.tenant,
                  fullName: profile.fullName,
                  preferredLanguage: profile.preferredLanguage,
                );
              }
            }
                     final syncKey =
             '${profile.id}|${profile.role.value}|${profile.activePropertyId ?? ''}';
         if (_lastPushSyncKey != syncKey) {
           _lastPushSyncKey = syncKey;
           unawaited(
             _messagingService.syncUserPushRegistration(
               uid: profile.id,
               propertyId: profile.activePropertyId,
               isOwner: profile.role == UserRole.owner,
               existingTokens: profile.fcmTokens,
             ),
           );
         }
          }
          _isInitializing = false;
          notifyListeners();
        },
        onError: (Object error) {
          _errorMessage = error.toString();
          _isInitializing = false;
          notifyListeners();
        },
      );
    });
  }

  Future<bool> sendOtp(String phoneInput) async {
    _isBusy = true;
    _errorMessage = null;
    _pendingPhone = AppValidators.normalizePhone(phoneInput);
    notifyListeners();

    final completer = Completer<bool>();

    await _authService.requestPrimaryOtp(
      phoneInput: phoneInput,
      forceResendingToken: _resendToken,
      callbacks: OtpRequestCallbacks(
        onCodeSent: (verificationId, resendToken) {
          _verificationId = verificationId;
          _resendToken = resendToken;
          _isBusy = false;
          notifyListeners();
          if (!completer.isCompleted) completer.complete(true);
        },
        onAutoVerified: (credential) {
          _isBusy = false;
          notifyListeners();
          if (!completer.isCompleted) completer.complete(true);
        },
        onError: (msg) {
          _errorMessage = msg;
          _isBusy = false;
          notifyListeners();
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );

    return completer.future;
  }

  Future<bool> verifyOtp(String smsCode) async {
    if (_verificationId == null) {
      _errorMessage = 'OTP session expired. Please request a new OTP.';
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authService.verifyPrimaryOtp(
        verificationId: _verificationId!,
        smsCode: smsCode,
      );
      _isBusy = false;
      notifyListeners();
      return true;
    } on fb_auth.FirebaseAuthException catch (e) {
      _errorMessage = e.message ?? 'Invalid OTP code';
      _isBusy = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isBusy = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> completeRoleRegistration({
    required UserRole role,
    required String fullName,
    String preferredLanguage = 'en',
  }) async {
    final fbUser = _firebaseUser;
    if (fbUser == null) return;

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _appUser = await _authService.createOrSyncUser(
        uid: fbUser.uid,
        phoneNumber: fbUser.phoneNumber ?? _pendingPhone ?? '',
        role: role,
        fullName: fullName.trim(),
        preferredLanguage: preferredLanguage,
      );
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> updateLanguagePreference(String langCode) async {
    final uid = _firebaseUser?.uid;
    if (uid != null && _appUser != null) {
      await _authService.updatePreferredLanguage(uid, langCode);
    }
  }

  Future<void> signOut() async {
    _verificationId = null;
    _resendToken = null;
    _pendingPhone = null;
    _lastPushSyncKey = null;
    await _authService.signOut();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userDocSub?.cancel();
    super.dispose();
  }
}
