import 'support/menu_fakes.dart';

import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/menu_scanner.dart';

class MockAuthRepo implements AuthRepository {
  String? sentPhone;
  bool verifyCalled = false;

  @override
  Future<AuthSession?> restore() async => null;

  @override
  Future<AuthSession> login(String email, String password) async =>
      const AuthSession('1', 'Test');

  @override
  Future<AuthSession> register(
    String name,
    String email,
    String password,
  ) async => const AuthSession('1', 'Test');

  @override
  Future<AuthSession> signInWithGoogle() async =>
      const AuthSession('google', 'Google food lover', provider: 'google');

  @override
  Future<AuthSession> signInWithApple() async =>
      const AuthSession('apple', 'Apple food lover', provider: 'apple');

  @override
  Future<void> resetPassword(String email) async {}

  @override
  Future<AuthSession?> sendPhoneCode(String phone) async {
    sentPhone = phone;
    return null;
  }

  @override
  Future<AuthSession> verifyPhoneCode(String phone, String code) async {
    verifyCalled = true;
    return const AuthSession('phone-user-id', 'Phone User');
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  group('Phone authentication flow', () {
    testWidgets('switches to phone sign in and sends code', (tester) async {
      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = MockAuthRepo();
      AuthSession? authenticatedSession;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AuthScreen(
            repository: repo,
            onAuthenticated: (s) => authenticatedSession = s,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final phoneBtn = find.text('Continue with phone');
      await tester.scrollUntilVisible(phoneBtn, 100);
      expect(phoneBtn, findsOneWidget);
      await tester.tap(phoneBtn);
      await tester.pumpAndSettle();

      // Should be in phone input mode
      expect(find.text('Sign in with\nyour number.'), findsOneWidget);
      expect(find.text('Send verification code'), findsOneWidget);

      // Enter phone number
      await tester.enterText(find.byType(TextFormField).first, '1012345678');
      await tester.tap(find.text('Send verification code'));
      await tester.pumpAndSettle();

      expect(repo.sentPhone, '+201012345678');
      expect(find.text('Verify your\nnumber.'), findsOneWidget);

      // Enter 6 digit OTP
      await tester.enterText(find.byType(TextFormField).first, '123456');
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();

      expect(repo.verifyCalled, true);
      expect(authenticatedSession?.userId, 'phone-user-id');
    });
  });

  group('AI Menu Scanner', () {
    testWidgets('renders menu scanner capture view and manual addition', (
      tester,
    ) async {
      await tester.pumpWidget(
        SocialScope(
          store: SocialStore()
            ..accountKind = 'business'
            ..profileUserId = 'owner',
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MenuScannerScreen(
              restaurantId: 'restaurant',
              repository: MenuMemoryRepository(),
              drafts: MenuTestDraftStore(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('AI Menu Scanner'), findsOneWidget);
      expect(find.text('Add photos'), findsOneWidget);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
    });
  });
}
