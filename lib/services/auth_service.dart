import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class Account {
  final String id;
  final String email;
  final String? name;
  final String? photo;
  final bool verified;
  const Account({
    required this.id,
    required this.email,
    this.name,
    this.photo,
    this.verified = true,
  });
}

enum AuthFailure {
  credentials('errCredentials'),
  emailUsed('errEmailUsed'),
  password('errPassword'),
  email('errEmail'),
  network('errNetwork'),
  tooMany('errMany'),
  recentLogin('errRecent'),
  other('errAuth');

  final String messageKey;
  const AuthFailure(this.messageKey);

  static AuthFailure fromCode(String code) => switch (code) {
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' ||
    'user-disabled' ||
    'INVALID_LOGIN_CREDENTIALS' => credentials,
    'email-already-in-use' => emailUsed,
    'weak-password' || 'password-does-not-meet-requirements' => password,
    'invalid-email' => email,
    'network-request-failed' => network,
    'too-many-requests' => tooMany,
    'requires-recent-login' || 'user-token-expired' => recentLogin,
    _ => other,
  };
}

class AuthException implements Exception {
  final AuthFailure failure;
  const AuthException(this.failure);
}

abstract class AuthService extends ChangeNotifier {
  Account? get account;
  Future<String?> idToken({bool fresh = false});
  Future<bool> signInWithGoogle();
  Future<void> signIn(String email, String password);
  Future<void> signUp(String name, String email, String password);
  Future<void> resetPassword(String email);
  Future<void> sendVerification();
  Future<void> refresh();
  Future<void> signOut();
  Future<void> deleteAccount();
}

class FirebaseAuthService extends AuthService {
  final FirebaseAuth _auth;
  Future<void>? _googleReady;

  FirebaseAuthService._(this._auth) {
    _auth.userChanges().listen((_) => notifyListeners());
  }

  static Future<AuthService?> start() async {
    try {
      await Firebase.initializeApp();
      return FirebaseAuthService._(FirebaseAuth.instance);
    } catch (error) {
      debugPrint('Sign-in is not available: $error');
      return null;
    }
  }

  @override
  Account? get account {
    final user = _auth.currentUser;
    if (user == null) return null;
    return Account(
      id: user.uid,
      email: user.email ?? '',
      name: user.displayName,
      photo:
          user.photoURL ??
          user.providerData.map((info) => info.photoURL).nonNulls.firstOrNull,
      verified: user.emailVerified,
    );
  }

  @override
  Future<String?> idToken({bool fresh = false}) async {
    try {
      return await _auth.currentUser?.getIdToken(fresh);
    } on FirebaseException catch (error) {
      debugPrint('Sign-in token failed: ${error.code}');
      return null;
    }
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (error) {
      throw AuthException(AuthFailure.fromCode(error.code));
    }
  }

  @override
  Future<bool> signInWithGoogle() => _guard(() async {
    final google = GoogleSignIn.instance;
    try {
      await (_googleReady ??= google.initialize());
      final user = await google.authenticate();
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: user.authentication.idToken),
      );
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      debugPrint('Google sign-in failed: $error');
      throw const AuthException(AuthFailure.other);
    }
  });

  @override
  Future<void> signIn(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> signUp(String name, String email, String password) =>
      _guard(() async {
        final created = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        try {
          if (name.isNotEmpty) await created.user?.updateDisplayName(name);
          await created.user?.sendEmailVerification();
        } on FirebaseException catch (error) {
          debugPrint('Account created, follow-up failed: ${error.code}');
        }
      });

  @override
  Future<void> resetPassword(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> sendVerification() =>
      _guard(() async => _auth.currentUser?.sendEmailVerification());

  @override
  Future<void> refresh() async {
    final user = _auth.currentUser;
    if (user == null || user.emailVerified) return;
    try {
      await user.reload();
      notifyListeners();
    } on FirebaseException catch (error) {
      debugPrint('Account refresh failed: ${error.code}');
    }
  }

  @override
  Future<void> signOut() => _guard(() async {
    await _auth.signOut();
    await _forgetGoogle();
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    await _auth.currentUser?.delete();
    await _forgetGoogle();
  });

  Future<void> _forgetGoogle() async {
    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize());
      await GoogleSignIn.instance.signOut();
    } on GoogleSignInException catch (error) {
      debugPrint('Google sign-out failed: $error');
    }
  }
}
