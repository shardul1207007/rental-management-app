import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';
import '../../models/user_model.dart';
import '../constants/app_constants.dart';
import '../constants/enums.dart';
import '../utils/validators.dart';

class OtpRequestCallbacks {
  const OtpRequestCallbacks({
    required this.onCodeSent,
    required this.onAutoVerified,
    required this.onError,
  });

  final void Function(String verificationId, int? resendToken) onCodeSent;
  final void Function(fb_auth.UserCredential credential) onAutoVerified;
  final void Function(String message) onError;
}

class AuthService {
  AuthService({
    fb_auth.FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? fb_auth.FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final fb_auth.FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  static const String _secondaryTenantVerifyAppName =
      'tenant_otp_verification_app';

  fb_auth.User? get currentFirebaseUser => _auth.currentUser;

  Stream<fb_auth.User?> get authStateChanges => _auth.authStateChanges();

  String _formatPhoneAuthError(
    fb_auth.FirebaseAuthException e, {
    bool isTenantOnboarding = false,
  }) {
    final msg = e.message ?? '';
    if (msg.contains('BILLING_NOT_ENABLED')) {
      return isTenantOnboarding
          ? 'BILLING_NOT_ENABLED: Firebase SMS requires a Blaze billing account. Use "Pre-Approve Phone Number" below (or a Firebase Test Phone Number in Console).'
          : 'BILLING_NOT_ENABLED: Real SMS OTP requires a Firebase Blaze billing account, or sign in with a Firebase Test Phone Number configured in Console.';
    }
    if (e.code == 'quota-exceeded' || e.code == 'too-many-requests') {
      return 'Daily SMS quota exceeded. Use Pre-Approve mode or a Firebase Test Phone Number.';
    }
    return msg.isNotEmpty ? msg : 'OTP verification failed (${e.code})';
  }

  Future<void> requestPrimaryOtp({
    required String phoneInput,
    int? forceResendingToken,
    required OtpRequestCallbacks callbacks,
  }) async {
    final normalizedPhone = AppValidators.normalizePhone(phoneInput);
    await _auth.verifyPhoneNumber(
      phoneNumber: normalizedPhone,
      forceResendingToken: forceResendingToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (fb_auth.PhoneAuthCredential credential) async {
        try {
          final result = await _auth.signInWithCredential(credential);
          callbacks.onAutoVerified(result);
        } on fb_auth.FirebaseAuthException catch (e) {
          callbacks.onError(_formatPhoneAuthError(e));
        }
      },
      verificationFailed: (fb_auth.FirebaseAuthException e) {
        callbacks.onError(_formatPhoneAuthError(e));
      },
      codeSent: (String verificationId, int? resendToken) {
        callbacks.onCodeSent(verificationId, resendToken);
      },
      codeAutoRetrievalTimeout: (String verificationId) {},
    );
  }

  Future<fb_auth.UserCredential> verifyPrimaryOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    final credential = fb_auth.PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    return _auth.signInWithCredential(credential);
  }

  /// Sends OTP to a prospective tenant's phone using an isolated secondary
  /// FirebaseApp so the active Owner session is never signed out.
  Future<void> requestTenantOnboardingOtp({
    required String tenantPhoneInput,
    required OtpRequestCallbacks callbacks,
  }) async {
    final normalizedPhone = AppValidators.normalizePhone(tenantPhoneInput);
    final secondaryAuth = await _getSecondaryAuth();

    await secondaryAuth.verifyPhoneNumber(
      phoneNumber: normalizedPhone,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (fb_auth.PhoneAuthCredential credential) async {
        try {
          final cred = await secondaryAuth.signInWithCredential(credential);
          await secondaryAuth.signOut();
          callbacks.onAutoVerified(cred);
        } on fb_auth.FirebaseAuthException catch (e) {
          callbacks.onError(
            _formatPhoneAuthError(e, isTenantOnboarding: true),
          );
        }
      },
      verificationFailed: (fb_auth.FirebaseAuthException e) {
        callbacks.onError(
          _formatPhoneAuthError(e, isTenantOnboarding: true),
        );
      },
      codeSent: (String verificationId, int? resendToken) {
        callbacks.onCodeSent(verificationId, resendToken);
      },
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  /// Verifies the 6-digit OTP on the secondary FirebaseApp and returns the
  /// verified tenant Firebase UID without interrupting the Owner session.
  Future<String?> verifyTenantOnboardingOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    final secondaryAuth = await _getSecondaryAuth();
    final credential = fb_auth.PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    final result = await secondaryAuth.signInWithCredential(credential);
    final verifiedUid = result.user?.uid;
    await secondaryAuth.signOut();
    return verifiedUid;
  }

  Future<fb_auth.FirebaseAuth> _getSecondaryAuth() async {
    FirebaseApp app;
    try {
      app = Firebase.app(_secondaryTenantVerifyAppName);
    } catch (_) {
      app = await Firebase.initializeApp(
        name: _secondaryTenantVerifyAppName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    return fb_auth.FirebaseAuth.instanceFor(app: app);
  }

  Future<User?> fetchUserProfile(String uid) async {
    final snap = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .get();
    if (!snap.exists || snap.data() == null) return null;
    return User.fromMap(snap.data()!, docId: snap.id);
  }

  Stream<User?> watchUserProfile(String uid) {
    return _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .snapshots()
        .map((snap) => snap.exists && snap.data() != null
            ? User.fromMap(snap.data()!, docId: snap.id)
            : null);
  }

  /// Creates or updates user profile and automatically binds any pre-approved
  /// active tenancy matching the authenticated phone number.
  Future<User> createOrSyncUser({
    required String uid,
    required String phoneNumber,
    required UserRole role,
    String? fullName,
    String preferredLanguage = 'en',
  }) async {
    final normalizedPhone = AppValidators.normalizePhone(phoneNumber);
    final now = DateTime.now();
    final userRef =
        _firestore.collection(AppConstants.usersCollection).doc(uid);
    final existingSnap = await userRef.get();

    String? matchedTenancyId;
    String? matchedPropertyId;

    if (role == UserRole.tenant) {
      final bound = await autoBindPreApprovedTenancy(
        tenantUid: uid,
        tenantPhone: normalizedPhone,
      );
      matchedTenancyId = bound?.tenancyId;
      matchedPropertyId = bound?.propertyId;
    }

    if (existingSnap.exists && existingSnap.data() != null) {
      final existing = User.fromMap(existingSnap.data()!, docId: existingSnap.id);
      final updated = existing.copyWith(
        phoneNumber: normalizedPhone,
        fullName: fullName ?? existing.fullName,
        role: role,
        preferredLanguage: preferredLanguage,
        activeTenancyId: matchedTenancyId ?? existing.activeTenancyId,
        activePropertyId: matchedPropertyId ?? existing.activePropertyId,
        updatedAt: now,
      );
      await userRef.set(updated.toMap(), SetOptions(merge: true));
      return updated;
    }

    final newUser = User(
      id: uid,
      phoneNumber: normalizedPhone,
      fullName: fullName,
      role: role,
      preferredLanguage: preferredLanguage,
      activePropertyId: matchedPropertyId,
      activeTenancyId: matchedTenancyId,
      createdAt: now,
      updatedAt: now,
    );
    await userRef.set(newUser.toMap());
    return newUser;
  }

  /// Checks if the owner pre-approved or assigned a tenancy for this phone
  /// number and binds the authenticated tenant UID to the tenancy, room & bills.
  Future<({String tenancyId, String propertyId})?> autoBindPreApprovedTenancy({
    required String tenantUid,
    required String tenantPhone,
  }) async {
    final normalizedPhone = AppValidators.normalizePhone(tenantPhone);

    // 1. Check already-bound active tenancies by UID
    var query = await _firestore
        .collection(AppConstants.tenanciesCollection)
        .where('tenant_uid', isEqualTo: tenantUid)
        .where('status', whereIn: ['active', 'notice_given'])
        .limit(1)
        .get();

    // 2. Otherwise check pre-approved active tenancies matching phone
    if (query.docs.isEmpty && normalizedPhone.isNotEmpty) {
      final preApprovedSnap = await _firestore
          .collection(AppConstants.tenanciesCollection)
          .where('tenant_phone', isEqualTo: normalizedPhone)
          .where('is_pre_approved', isEqualTo: true)
          .get();

      final matchingDocs = preApprovedSnap.docs.where((d) {
        final status = d.data()['status'] as String?;
        return status == 'active' || status == 'notice_given';
      }).toList();

      if (matchingDocs.isNotEmpty) {
        return _bindTenancyDoc(
          tenancyDoc: matchingDocs.first,
          tenantUid: tenantUid,
          normalizedPhone: normalizedPhone,
        );
      }
      return null;
    }

    if (query.docs.isEmpty) return null;

    return _bindTenancyDoc(
      tenancyDoc: query.docs.first,
      tenantUid: tenantUid,
      normalizedPhone: normalizedPhone,
    );
  }

  Future<({String tenancyId, String propertyId})> _bindTenancyDoc({
    required QueryDocumentSnapshot<Map<String, dynamic>> tenancyDoc,
    required String tenantUid,
    required String normalizedPhone,
  }) async {
    final data = tenancyDoc.data();
    final propertyId = data['property_id'] as String? ?? '';
    final roomId = data['room_id'] as String? ?? '';
    final existingUid = data['tenant_uid'] as String?;

    final batch = _firestore.batch();
    var hasWrites = false;

    if (existingUid != tenantUid) {
      batch.update(tenancyDoc.reference, {
        'tenant_uid': tenantUid,
        'is_phone_otp_verified': true,
        'updated_at': FieldValue.serverTimestamp(),
      });
      hasWrites = true;

      if (roomId.isNotEmpty) {
        batch.update(
          _firestore.collection(AppConstants.roomsCollection).doc(roomId),
          {
            'current_tenant_uid': tenantUid,
            'updated_at': FieldValue.serverTimestamp(),
          },
        );
      }
    }

    // Link any unpaid/pending monthly bills for this tenancy
    if (normalizedPhone.isNotEmpty) {
      final billsSnap = await _firestore
          .collection(AppConstants.monthlyBillsCollection)
          .where('tenant_phone', isEqualTo: normalizedPhone)
          .get();
      for (final billDoc in billsSnap.docs) {
        if (billDoc.data()['tenancy_id'] == tenancyDoc.id &&
            billDoc.data()['tenant_uid'] != tenantUid) {
          batch.update(billDoc.reference, {'tenant_uid': tenantUid});
          hasWrites = true;
        }
      }
    }

    if (hasWrites) {
      await batch.commit();
    }

    return (tenancyId: tenancyDoc.id, propertyId: propertyId);
  }

  Future<void> updatePreferredLanguage(String uid, String langCode) async {
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'preferred_language': langCode,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }
}
