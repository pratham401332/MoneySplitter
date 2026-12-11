import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/expense_models.dart';

/// Lightweight immutable snapshot of the authenticated user, decoupled from
/// Firebase SDK types so UI widgets and tests remain platform-agnostic.
@immutable
class AuthSession {
  final String uid;
  final String email;
  final String? displayName;
  final List<String> providerIds;

  const AuthSession({
    required this.uid,
    required this.email,
    this.displayName,
    this.providerIds = const [],
  });

  bool get hasPasswordProvider => providerIds.contains('password');
  bool get hasGoogleProvider => providerIds.contains('google.com');
}

enum AuthResultStatus {
  success,
  cancelled,
  needsLinking,
  failure,
}

@immutable
class AuthResult {
  final AuthResultStatus status;
  final AuthSession? session;
  final String? message;

  const AuthResult._({
    required this.status,
    this.session,
    this.message,
  });

  const AuthResult.success(AuthSession session, {String? message})
      : this._(
          status: AuthResultStatus.success,
          session: session,
          message: message,
        );

  const AuthResult.cancelled() : this._(status: AuthResultStatus.cancelled);

  const AuthResult.needsLinking(String message)
      : this._(status: AuthResultStatus.needsLinking, message: message);

  const AuthResult.failure(String message)
      : this._(status: AuthResultStatus.failure, message: message);

  bool get isSuccess => status == AuthResultStatus.success;
}

/// Abstract authentication & user-profile contract consumed by Riverpod
/// providers and mockable in offline widget tests.
abstract class AuthService {
  Stream<AuthSession?> get authStateChanges;
  AuthSession? get currentSession;
  bool get hasPendingCredentialLink;

  Stream<UserProfile?> watchUserProfile(String uid);

  Future<AuthResult> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<AuthResult> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
    String? upiId,
  });

  Future<AuthResult> signInWithGoogle();

  /// Links a previously held Google credential to the currently signed-in user,
  /// or initiates Google Sign-In to link it to the active account.
  Future<AuthResult> linkGoogleAccount();

  /// Links an Email/Password credential to the currently signed-in user.
  Future<AuthResult> linkEmailAndPassword({
    required String email,
    required String password,
  });

  Future<void> updateUpiId(String? upiId);

  Future<void> signOut();
}

/// Production [AuthService] backed by [FirebaseAuth], [GoogleSignIn], and
/// Cloud Firestore (`users/{uid}`).
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _googleSignIn;

  Future<void>? _googleInitFuture;
  AuthCredential? _pendingLinkCredential;
  String? _pendingLinkEmail;

  FirebaseAuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  static const String _genericSignInError =
      'Invalid email or password. Please check your credentials and try again.';
  static const String _genericRegisterError =
      'Unable to complete registration with these details. Please verify your inputs or try signing in.';

  AuthSession? _toSession(User? user) {
    if (user == null) return null;
    return AuthSession(
      uid: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
      providerIds: user.providerData.map((p) => p.providerId).toList(),
    );
  }

  @override
  Stream<AuthSession?> get authStateChanges =>
      _auth.userChanges().map(_toSession);

  @override
  AuthSession? get currentSession => _toSession(_auth.currentUser);

  @override
  bool get hasPendingCredentialLink => _pendingLinkCredential != null;

  @override
  Stream<UserProfile?> watchUserProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return UserProfile.fromMap(data, uid: doc.id);
    });
  }

  Future<void> _ensureGoogleInitialized() {
    return _googleInitFuture ??= _googleSignIn.initialize();
  }

  /// Ensures exactly one `users/{uid}` profile exists without overwriting
  /// previously saved `upiId` or custom `name` during subsequent logins.
  Future<void> _ensureUserProfile(
    User user, {
    String? fallbackName,
    String? initialUpiId,
  }) async {
    final docRef = _firestore.collection('users').doc(user.uid);
    final now = DateTime.now();

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) {
        final resolvedName = _resolveName(
          preferred: fallbackName,
          user: user,
        );
        final profile = UserProfile(
          uid: user.uid,
          name: resolvedName,
          email: (user.email ?? '').trim().toLowerCase(),
          upiId: _cleanOptional(initialUpiId),
          updatedAt: now,
        );
        tx.set(docRef, profile.toMap());
        return;
      }

      final existing = UserProfile.fromMap(snap.data()!, uid: user.uid);
      final nextEmail = (user.email ?? existing.email).trim().toLowerCase();
      final nextName = existing.name.trim().isNotEmpty
          ? existing.name
          : _resolveName(preferred: fallbackName, user: user);

      if (nextEmail != existing.email || nextName != existing.name) {
        tx.update(docRef, {
          'email': nextEmail,
          'name': nextName,
          'updatedAt': Timestamp.fromDate(now),
        });
      }
    });
  }

  String _resolveName({String? preferred, required User user}) {
    final trimmedPreferred = preferred?.trim();
    if (trimmedPreferred != null && trimmedPreferred.isNotEmpty) {
      return trimmedPreferred;
    }
    final display = user.displayName?.trim();
    if (display != null && display.isNotEmpty) {
      return display;
    }
    final email = user.email ?? '';
    if (email.contains('@')) {
      return email.split('@').first;
    }
    return 'MoneySplitter User';
  }

  String? _cleanOptional(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  @override
  Future<AuthResult> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      return const AuthResult.failure('Please enter your email and password.');
    }

    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        return const AuthResult.failure(_genericSignInError);
      }
      await _ensureUserProfile(user);
      return AuthResult.success(_toSession(user)!);
    } on FirebaseAuthException catch (e) {
      return AuthResult.failure(_mapSignInError(e.code));
    } catch (_) {
      return const AuthResult.failure(
        'Sign-in failed due to an unexpected error. Please try again.',
      );
    }
  }

  @override
  Future<AuthResult> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
    String? upiId,
  }) async {
    final trimmedName = name.trim();
    final normalizedEmail = email.trim();

    if (trimmedName.isEmpty) {
      return const AuthResult.failure('Please enter your name.');
    }
    if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
      return const AuthResult.failure('Please enter a valid email address.');
    }
    if (password.length < 6) {
      return const AuthResult.failure(
        'Password must be at least 6 characters long.',
      );
    }

    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = cred.user;
      if (user == null) {
        return const AuthResult.failure(_genericRegisterError);
      }

      await user.updateDisplayName(trimmedName);
      await user.reload();
      final refreshedUser = _auth.currentUser ?? user;

      await _ensureUserProfile(
        refreshedUser,
        fallbackName: trimmedName,
        initialUpiId: upiId,
      );

      return AuthResult.success(_toSession(refreshedUser)!);
    } on FirebaseAuthException catch (e) {
      return AuthResult.failure(_mapRegisterError(e.code));
    } catch (_) {
      return const AuthResult.failure(
        'Registration failed due to an unexpected error. Please try again.',
      );
    }
  }

  Future<AuthCredential?> _obtainGoogleCredential() async {
    await _ensureGoogleInitialized();

    if (!_googleSignIn.supportsAuthenticate()) {
      return null;
    }

    final account = await _googleSignIn.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw FirebaseAuthException(
        code: 'missing-google-id-token',
        message: 'Google Sign-In did not return an ID token.',
      );
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    try {
      UserCredential cred;
      if (kIsWeb && !_googleSignIn.supportsAuthenticate()) {
        cred = await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final credential = await _obtainGoogleCredential();
        if (credential == null) {
          return const AuthResult.failure(
            'Google Sign-In is not supported on this platform.',
          );
        }
        cred = await _auth.signInWithCredential(credential);
      }

      final user = cred.user;
      if (user == null) {
        return const AuthResult.failure('Google Sign-In could not be completed.');
      }

      _pendingLinkCredential = null;
      _pendingLinkEmail = null;
      await _ensureUserProfile(user);
      return AuthResult.success(_toSession(user)!);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const AuthResult.cancelled();
      }
      return const AuthResult.failure(
        'Google Sign-In could not be completed. Please try again.',
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'account-exists-with-different-credential') {
        if (e.credential != null) {
          _pendingLinkCredential = e.credential;
          _pendingLinkEmail = e.email?.trim().toLowerCase();
        }
        return const AuthResult.needsLinking(
          'Please sign in with your existing Email & Password first. Once signed in, you can securely link Google from your Account menu.',
        );
      }
      return AuthResult.failure(_mapGoogleError(e.code));
    } catch (_) {
      return const AuthResult.failure(
        'Google Sign-In failed due to an unexpected error. Please try again.',
      );
    }
  }

  @override
  Future<AuthResult> linkGoogleAccount() async {
    final user = _auth.currentUser;
    if (user == null) {
      return const AuthResult.failure('Please sign in first before linking.');
    }

    try {
      AuthCredential? credential = _pendingLinkCredential;
      if (credential != null &&
          _pendingLinkEmail != null &&
          user.email != null &&
          _pendingLinkEmail != user.email!.trim().toLowerCase()) {
        // Never link a pending credential meant for a different email.
        credential = null;
        _pendingLinkCredential = null;
        _pendingLinkEmail = null;
      }

      if (credential == null) {
        if (kIsWeb && !_googleSignIn.supportsAuthenticate()) {
          final linked = await user.linkWithPopup(GoogleAuthProvider());
          final refreshed = linked.user ?? _auth.currentUser ?? user;
          await _ensureUserProfile(refreshed);
          return AuthResult.success(
            _toSession(refreshed)!,
            message: 'Google account linked successfully.',
          );
        }
        credential = await _obtainGoogleCredential();
      }

      if (credential == null) {
        return const AuthResult.failure(
          'Google account linking is not supported on this platform.',
        );
      }

      final linked = await user.linkWithCredential(credential);
      _pendingLinkCredential = null;
      _pendingLinkEmail = null;

      await (linked.user ?? user).reload();
      final refreshed = _auth.currentUser ?? linked.user ?? user;
      await _ensureUserProfile(refreshed);

      return AuthResult.success(
        _toSession(refreshed)!,
        message: 'Google account linked successfully.',
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return const AuthResult.cancelled();
      }
      return const AuthResult.failure(
        'Could not link Google account. Please try again.',
      );
    } on FirebaseAuthException catch (e) {
      _pendingLinkCredential = null;
      _pendingLinkEmail = null;
      return AuthResult.failure(_mapLinkError(e.code));
    } catch (_) {
      return const AuthResult.failure(
        'Could not link Google account due to an unexpected error.',
      );
    }
  }

  @override
  Future<AuthResult> linkEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const AuthResult.failure('Please sign in first before linking.');
    }

    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
      return const AuthResult.failure('Please enter a valid email address.');
    }
    if (password.length < 6) {
      return const AuthResult.failure(
        'Password must be at least 6 characters long.',
      );
    }

    try {
      final credential = EmailAuthProvider.credential(
        email: normalizedEmail,
        password: password,
      );
      final linked = await user.linkWithCredential(credential);
      await (linked.user ?? user).reload();
      final refreshed = _auth.currentUser ?? linked.user ?? user;
      await _ensureUserProfile(refreshed);

      return AuthResult.success(
        _toSession(refreshed)!,
        message: 'Email & Password sign-in linked successfully.',
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult.failure(_mapLinkError(e.code));
    } catch (_) {
      return const AuthResult.failure(
        'Could not link Email & Password due to an unexpected error.',
      );
    }
  }

  @override
  Future<void> updateUpiId(String? upiId) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _ensureUserProfile(user);
    await _firestore.collection('users').doc(user.uid).update({
      'upiId': _cleanOptional(upiId),
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });
  }

  @override
  Future<void> signOut() async {
    _pendingLinkCredential = null;
    _pendingLinkEmail = null;
    try {
      await _ensureGoogleInitialized();
      await _googleSignIn.signOut();
    } catch (_) {
      // Ignore Google sign-out errors if user signed in via Email/Password.
    }
    await _auth.signOut();
  }

  String _mapSignInError(String code) {
    switch (code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-email':
        return _genericSignInError;
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      default:
        return 'Unable to sign in right now. Please try again.';
    }
  }

  String _mapRegisterError(String code) {
    switch (code) {
      case 'weak-password':
        return 'Password must be at least 6 characters long.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'email-already-in-use':
      case 'operation-not-allowed':
        return _genericRegisterError;
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      default:
        return _genericRegisterError;
    }
  }

  String _mapGoogleError(String code) {
    switch (code) {
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      case 'user-disabled':
        return 'This account is currently unavailable.';
      default:
        return 'Google Sign-In could not be completed. Please try again.';
    }
  }

  String _mapLinkError(String code) {
    switch (code) {
      case 'provider-already-linked':
        return 'This sign-in method is already linked to your account.';
      case 'credential-already-in-use':
      case 'email-already-in-use':
        return 'This credential cannot be linked to your current account.';
      case 'weak-password':
        return 'Password must be at least 6 characters long.';
      case 'requires-recent-login':
        return 'For your security, please sign out and sign back in before linking.';
      case 'network-request-failed':
        return 'Network error. Please check your internet connection.';
      default:
        return 'Unable to link sign-in method right now. Please try again.';
    }
  }
}
