import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'account_closure_service.dart';
import 'auth.dart';

class FirebaseAuthRepository
    implements AuthRepository, AccountClosureAuthentication {
  FirebaseAuthRepository({FirebaseAuth? auth, this._googleCredential})
    : _auth = auth ?? FirebaseAuth.instance;
  final Future<OAuthCredential> Function()? _googleCredential;
  static Future<void>? _googleInitialization;
  static Future<OAuthCredential> _nativeGoogleCredential() async {
    await (_googleInitialization ??= GoogleSignIn.instance.initialize());
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google sign-in did not return an identity token.');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  final FirebaseAuth _auth;
  String? _verificationId;
  PhoneAuthCredential? _instantCredential;

  AuthSession _session(
    User user, {
    bool fresh = false,
    String provider = 'email',
  }) {
    return AuthSession(
      user.uid,
      user.displayName ?? '',
      email: user.email,
      provider: provider,
      fresh: fresh,
    );
  }

  @override
  Future<AuthSession?> restore() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    await user.reload();
    final current = _auth.currentUser;
    if (current == null) return null;
    return _session(current);
  }

  @override
  Future<AuthSession> login(String email, String password) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw StateError('Sign-in did not return an account.');
      }
      return _session(user);
    } on FirebaseAuthException catch (error) {
      throw StateError(_message(error));
    }
  }

  @override
  Future<AuthSession> register(
    String name,
    String email,
    String password,
  ) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw StateError('Account creation did not return an account.');
      }
      final trimmed = name.trim();
      if (trimmed.isNotEmpty) {
        await user.updateDisplayName(trimmed);
        await user.reload();
      }
      return _session(_auth.currentUser ?? user, fresh: true);
    } on FirebaseAuthException catch (error) {
      throw StateError(_message(error));
    }
  }

  // The isolated iOS demo has no Google OAuth client. Firebase Auth hosts
  // the provider chooser locally and handles its own app-ID callback.
  bool get _useNativeGoogle =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          (defaultTargetPlatform == TargetPlatform.iOS &&
              _auth.app.options.projectId != 'demo-dishcrave'));

  @override
  Future<AuthSession> signInWithGoogle() async {
    if (_googleCredential == null && !_useNativeGoogle) {
      return _federated(GoogleAuthProvider(), 'google');
    }
    try {
      final credential = await (_googleCredential ?? _nativeGoogleCredential)();
      final current = _auth.currentUser;
      final result = current?.isAnonymous == true
          ? await current!.linkWithCredential(credential)
          : await _auth.signInWithCredential(credential);
      if (result.user == null) {
        throw StateError('Sign-in did not return an account.');
      }
      return _session(
        result.user!,
        provider: 'google',
        fresh: result.additionalUserInfo?.isNewUser ?? false,
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthCanceled();
      }
      throw StateError(
        'Google sign-in could not be completed. Please try again.',
      );
    } on FirebaseAuthException catch (error) {
      throw StateError(_message(error));
    }
  }

  @override
  Future<AuthSession> signInWithApple() {
    return _federated(
      AppleAuthProvider()
        ..addScope('email')
        ..addScope('name'),
      'apple',
    );
  }

  Future<AuthSession> _federated(AuthProvider provider, String name) async {
    try {
      final current = _auth.currentUser;
      final result =
          current == null || (name == 'google' && !current.isAnonymous)
          ? (kIsWeb
                ? await _auth.signInWithPopup(provider)
                : await _auth.signInWithProvider(provider))
          : (kIsWeb
                ? await current.linkWithPopup(provider)
                : await current.linkWithProvider(provider));
      final user = result.user;
      if (user == null) {
        throw StateError('Sign-in did not return an account.');
      }
      return _session(
        user,
        provider: name,
        fresh: result.additionalUserInfo?.isNewUser ?? false,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code == 'canceled' ||
          error.code == 'web-context-canceled' ||
          error.code == 'unknown') {
        final message = (error.message ?? '').toLowerCase();
        if (error.code != 'unknown' || message.contains('cancel')) {
          throw const AuthCanceled();
        }
      }
      throw StateError(_message(error));
    }
  }

  @override
  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      throw StateError(_message(error));
    }
  }

  @override
  Future<AuthSession?> sendPhoneCode(String phone) {
    final completer = Completer<AuthSession?>();
    _instantCredential = null;
    _verificationId = null;
    _auth.verifyPhoneNumber(
      phoneNumber: phone,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        _instantCredential = credential;
        try {
          final session = await _signInWithPhone(credential);
          if (!completer.isCompleted) completer.complete(session);
        } on FirebaseAuthException catch (error) {
          if (!completer.isCompleted) {
            completer.completeError(StateError(_message(error)));
          }
        }
      },
      verificationFailed: (error) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(_message(error)));
        }
      },
      codeSent: (verificationId, _) {
        _verificationId = verificationId;
        if (!completer.isCompleted) completer.complete(null);
      },
      codeAutoRetrievalTimeout: (verificationId) {
        _verificationId = verificationId;
      },
    );
    return completer.future.timeout(
      const Duration(seconds: 70),
      onTimeout: () => throw StateError(
        'Firebase did not send a code in time. Try the test number 1000000000.',
      ),
    );
  }

  @override
  Future<AuthSession> verifyPhoneCode(String phone, String code) async {
    final instant = _instantCredential;
    if (instant != null) {
      _instantCredential = null;
      return _signInWithPhone(instant);
    }
    final verificationId = _verificationId;
    if (verificationId == null) {
      throw StateError('Send a verification code before entering it.');
    }
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: code.trim(),
      );
      return await _signInWithPhone(credential);
    } on FirebaseAuthException catch (error) {
      throw StateError(_message(error));
    }
  }

  Future<AuthSession> _signInWithPhone(PhoneAuthCredential credential) async {
    final current = _auth.currentUser;
    final result = current == null
        ? await _auth.signInWithCredential(credential)
        : await current.linkWithCredential(credential);
    final user = result.user;
    if (user == null) {
      throw StateError('Phone sign-in did not return an account.');
    }
    return _session(
      user,
      provider: 'phone',
      fresh: result.additionalUserInfo?.isNewUser ?? true,
    );
  }

  User _closureUser(String uid) {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('Account changed before verification.');
    }
    return user;
  }

  @override
  String? get authenticatedClosureUid => _auth.currentUser?.uid;

  @override
  Set<ClosureSignInMethod> closureSignInMethods(String uid) => {
    for (final provider in _closureUser(uid).providerData)
      ?switch (provider.providerId) {
        'apple.com' => ClosureSignInMethod.apple,
        'google.com' => ClosureSignInMethod.google,
        'password' => ClosureSignInMethod.password,
        'phone' => ClosureSignInMethod.phone,
        _ => null,
      },
  };

  @override
  Future<void> reauthenticateForClosure(
    String uid,
    ClosureSignInMethod method, {
    String? password,
    String? phoneChallenge,
    String? smsCode,
  }) async {
    final user = _closureUser(uid);
    if (!closureSignInMethods(uid).contains(method)) {
      throw StateError('This method is not connected to the current account.');
    }
    try {
      Future<UserCredential> provider(AuthProvider value) => kIsWeb
          ? user.reauthenticateWithPopup(value)
          : user.reauthenticateWithProvider(value);
      final result = switch (method) {
        ClosureSignInMethod.apple => await provider(AppleAuthProvider()),
        ClosureSignInMethod.google
            when _googleCredential != null || _useNativeGoogle =>
          await user.reauthenticateWithCredential(
            await (_googleCredential ?? _nativeGoogleCredential)(),
          ),
        ClosureSignInMethod.google => await provider(GoogleAuthProvider()),
        ClosureSignInMethod.password => await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: password!),
        ),
        ClosureSignInMethod.phone => await user.reauthenticateWithCredential(
          PhoneAuthProvider.credential(
            verificationId: phoneChallenge!,
            smsCode: smsCode!,
          ),
        ),
      };
      _closureUser(uid);
      if (result.user?.uid != uid) throw StateError('Account did not match.');
      if (method == ClosureSignInMethod.apple) {
        final code = result.additionalUserInfo?.authorizationCode;
        final credential = result.credential;
        final accessToken = credential is OAuthCredential
            ? credential.accessToken
            : null;
        if (code != null &&
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.macOS)) {
          await _auth.revokeTokenWithAuthorizationCode(code);
        } else if (accessToken != null) {
          await _auth.revokeAccessToken(accessToken);
        } else {
          throw StateError('Apple did not return credentials for revocation.');
        }
        _closureUser(uid);
      }
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthCanceled();
      }
      rethrow;
    } on FirebaseAuthException catch (error) {
      if (const {
            'canceled',
            'web-context-canceled',
            'popup-closed-by-user',
            'cancelled-popup-request',
          }.contains(error.code) ||
          (error.code == 'unknown' &&
              (error.message ?? '').toLowerCase().contains('cancel'))) {
        throw const AuthCanceled();
      }
      rethrow;
    }
  }

  @override
  Future<String?> sendClosurePhoneCode(String uid) async {
    final number = _closureUser(uid).phoneNumber;
    if (number == null ||
        !closureSignInMethods(uid).contains(ClosureSignInMethod.phone)) {
      throw StateError('No phone is connected to the current account.');
    }
    final challenge = Completer<String?>();
    var active = true, handlingAutomatic = false;
    void finish(String? result) {
      if (active && !challenge.isCompleted) challenge.complete(result);
    }

    void fail(Object error, [StackTrace? stack]) {
      if (active && !challenge.isCompleted) {
        challenge.completeError(error, stack);
      }
    }

    try {
      unawaited(
        _auth
            .verifyPhoneNumber(
              phoneNumber: number,
              timeout: const Duration(seconds: 60),
              verificationCompleted: (credential) async {
                if (!active || challenge.isCompleted || handlingAutomatic) {
                  return;
                }
                handlingAutomatic = true;
                try {
                  final result = await _closureUser(uid)
                      .reauthenticateWithCredential(credential);
                  _closureUser(uid);
                  if (result.user?.uid != uid) {
                    throw StateError('Account did not match.');
                  }
                  finish(null);
                } catch (error, stack) {
                  fail(error, stack);
                }
              },
              verificationFailed: fail,
              codeSent: (id, _) {
                if (!handlingAutomatic) finish(id);
              },
              codeAutoRetrievalTimeout: (id) {
                if (!handlingAutomatic) finish(id);
              },
            )
            .catchError(fail),
      );
      return await challenge.future.timeout(const Duration(seconds: 70));
    } finally {
      active = false;
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    if (!kIsWeb && _googleInitialization != null) {
      // This clears the app's Google session without disconnecting its grant.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        /* Firebase is already signed out. */
      }
    }
  }

  String _message(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-phone-number':
        return 'Enter a valid phone number, including the country code.';
      case 'invalid-verification-code':
        return 'That code does not match. Check the text and try again.';
      case 'session-expired':
      case 'code-expired':
        return 'That code expired. Send a new one.';
      case 'quota-exceeded':
      case 'billing-not-enabled':
        return 'Real SMS needs a paid Firebase plan. Use test number 1000000000 and code 123456.';
      case 'missing-client-identifier':
      case 'app-not-authorized':
        return 'This iPhone build is not authorized for text-message sign-in yet.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'That email or password does not match an account.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Log in instead.';
      case 'weak-password':
        return 'Use a password with at least 6 characters.';
      case 'operation-not-allowed':
        return 'Firebase blocked this sign-in method. Phone is on, but real SMS needs billing. Use 1000000000 / 123456.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment and try again.';
      case 'network-request-failed':
        return 'Could not reach Firebase. Check your connection and try again.';
      default:
        return error.message ?? 'Could not connect. Please try again.';
    }
  }
}
