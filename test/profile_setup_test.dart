import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_remote.dart';
import 'package:dishcrave_flutter/profile_setup.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart';

class _SavedProfiles extends ProfileDirectory {
  final records = <String, ProfileRecord>{};

  @override
  Future<ProfileRecord?> load(String userId) async => records[userId];

  @override
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  }) async {
    records[userId] = ProfileRecord(
      draft: ProfileDraft.fromJson(draft.toJson()),
      profileComplete: profileComplete,
      accountKind: accountKind,
      displayName: displayName,
      handle: handle,
    );
  }
}

void main() {
  testWidgets('a taken username stays on the reviewer details step', (
    tester,
  ) async {
    await launch(
      tester,
      preferences: {'social.onboarding': true},
      auth: FakeAuth(),
    );
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Test food lover');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'reviewer');
    expect(find.text('Connected to your Google account 🔒'), findsNothing);
    expect(find.textContaining('signs you in'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'maya.tastes');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('@maya.tastes is already at the table.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    expect(find.text('Hey there, foodie! 👋'), findsOneWidget);
  });

  testWidgets('leaving setup keeps the name for the next sign-in', (
    tester,
  ) async {
    final auth = FakeAuth();
    await launch(tester, preferences: {'social.onboarding': true}, auth: auth);
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Test food lover');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'reviewer');
    await tester.enterText(find.byType(TextField).at(0), 'Nour');
    await tester.pump();
    expect(find.text('Nour'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('setup-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-back')));
    await tester.pumpAndSettle();
    expect(find.text('Good food.\nBetter together.'), findsOneWidget);
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'reviewer');
    expect(find.text('Hey there, foodie! 👋'), findsOneWidget);
    expect(find.text('Nour'), findsNothing);
  });

  testWidgets('business setup uses private details and opens the dashboard', (
    tester,
  ) async {
    await launch(
      tester,
      preferences: {'social.onboarding': true},
      auth: FakeAuth(),
    );
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Test food lover');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'owner@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'business');
    expect(find.text('Set up your account'), findsOneWidget);
    expect(find.text('Owner or manager name'), findsOneWidget);
    expect(find.text('Username'), findsNothing);
    expect(find.byTooltip('Profile photo'), findsNothing);
    await tester.enterText(find.byType(TextField).at(0), 'Private owner name');
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('permissions-optional')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('permissions-optional')));
    await tester.pumpAndSettle();
    expect(find.text("You're All Set!"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    expect(find.text('Set up your restaurant'), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Dashboard')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    expect(find.text('Restaurant profile'), findsOneWidget);
    expect(find.text('Private owner name'), findsNothing);
    await tester.tap(find.byTooltip('Profile settings'));
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsNothing);
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('a finished profile is skipped on the next sign-in', (
    tester,
  ) async {
    final auth = FakeAuth();
    await launch(
      tester,
      preferences: {'social.onboarding': true},
      auth: auth,
      directory: _SavedProfiles(),
    );
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Test food lover');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    await finishReviewerSetup(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    expect(find.text('Food critic'), findsOneWidget);
    await tester.tap(find.byTooltip('Profile settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Home')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-next')), findsNothing);
  });

  testWidgets('Apple private relay email stays locked and unchanged', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    await store.beginProfile(
      userId: 'apple-user',
      suggestedName: 'Lina',
      email: 'xyz@privaterelay.appleid.com',
      provider: 'apple',
    );
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileSetupFlow(
            onEnterApp: (_) async => true,
            onLeave: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'reviewer');
    expect(find.text('xyz@privaterelay.appleid.com'), findsOneWidget);
    expect(find.text('Connected to your Apple account 🔒'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    store.dispose();
  });

  testWidgets('Google demo explains a missing email', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    await store.enterProviderDemo('Google');
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileSetupFlow(
            onEnterApp: (_) async => true,
            onLeave: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await selectSetupRole(tester, 'reviewer');
    expect(find.text('Hey there, foodie! 👋'), findsOneWidget);
    expect(
      find.text(
        'Google didn\'t share an email. You can add a public contact later.',
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(store.draft.email, isEmpty);
    store.dispose();
  });
}
