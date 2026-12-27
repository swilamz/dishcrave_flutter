import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/firebase_auth_repository.dart';

class TestUser implements User {
  TestUser(this.uid, {this.isAnonymous = false});
  @override
  final String uid;
  @override
  final bool isAnonymous;
  @override
  String? get displayName => 'Test user';
  @override
  String? get email => 'qa@example.invalid';
  int links = 0;
  @override
  Future<UserCredential> linkWithCredential(AuthCredential credential) async {
    links++;
    return TestCredential(this);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TestCredential implements UserCredential {
  TestCredential(this.user);
  @override
  final User user;
  @override
  AdditionalUserInfo? get additionalUserInfo => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TestFirebaseAuth implements FirebaseAuth {
  TestFirebaseAuth(this.currentUser);
  @override
  User? currentUser;
  int signIns = 0;
  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    signIns++;
    currentUser = TestUser('google-user');
    return TestCredential(currentUser!);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DemoApp extends Fake implements FirebaseApp {
  @override
  FirebaseOptions get options => const FirebaseOptions(
    apiKey: 'test',
    appId: 'test',
    messagingSenderId: 'test',
    projectId: 'demo-dishcrave',
  );
}

class _DemoAuth extends TestFirebaseAuth {
  _DemoAuth(super.currentUser);
  @override
  FirebaseApp get app => _DemoApp();
  @override
  Future<UserCredential> signInWithProvider(AuthProvider provider) async {
    expect(provider.providerId, 'google.com');
    return TestCredential(TestUser('demo-user'));
  }
}

void main() {
  test(
    'iOS demo uses the emulator Google provider without the native SDK',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final auth = _DemoAuth(null);
      final session = await FirebaseAuthRepository(auth: auth)
          .signInWithGoogle();
      expect(session.userId, 'demo-user');
      expect(session.provider, 'google');
      expect(auth.signIns, 0);
    },
  );

  test('Google credential sign-in returns the authenticated identity without linking a stale account', () async {
    final prior = TestUser('stale-user'), auth = TestFirebaseAuth(prior);
    final repo = FirebaseAuthRepository(
      auth: auth,
      googleCredential: () async =>
          GoogleAuthProvider.credential(idToken: 'qa-token'),
    );
    final result = await repo.signInWithGoogle();
    expect(result.userId, 'google-user');
    expect(result.provider, 'google');
    expect(auth.signIns, 1);
    expect(prior.links, 0);
  });
  test('anonymous users retain their identity when linking Google', () async {
    final guest = TestUser('guest-user', isAnonymous: true),
        auth = TestFirebaseAuth(null);
    auth.currentUser = guest;
    final repo = FirebaseAuthRepository(
      auth: auth,
      googleCredential: () async =>
          GoogleAuthProvider.credential(idToken: 'qa-token'),
    );
    final result = await repo.signInWithGoogle();
    expect(result.userId, 'guest-user');
    expect(guest.links, 1);
    expect(auth.signIns, 0);
  });
  test('native Google cancellation is handled as cancellation, not false login success', () async {
    final auth = TestFirebaseAuth(null),
        repo = FirebaseAuthRepository(
          auth: auth,
          googleCredential: () async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
          ),
        );
    await expectLater(repo.signInWithGoogle(), throwsA(isA<AuthCanceled>()));
    expect(auth.signIns, 0);
  });
}
