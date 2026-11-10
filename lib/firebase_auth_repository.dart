import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'auth.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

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

  @override
  Future<AuthSession> signInWithGoogle() {
    return _federated(
      GoogleAuthProvider()
        ..addScope('email')
        ..addScope('profile'),
      'google',
    );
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
      final result = current == null
          ? await _auth.signInWithProvider(provider)
          : await current.linkWithProvider(provider);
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

  @override
  Future<void> signOut() => _auth.signOut();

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
