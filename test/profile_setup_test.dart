import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile_setup.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart';

void main() {
  testWidgets('a taken username stays on the first step', (tester) async {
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
    await tester.enterText(find.byType(TextField).at(0), 'Nour');
    await tester.pump();
    expect(find.text('Nour'), findsWidgets);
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
    expect(find.text('Hey there, foodie! 👋'), findsOneWidget);
    expect(find.text('Nour'), findsNothing);
  });

  testWidgets('business setup opens the business dashboard', (tester) async {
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
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-business')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    expect(find.text('Let\'s put your spot on the map! 📍'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Golden Crumb');
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    while (find.byKey(const ValueKey('setup-skip')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('setup-skip')));
      await tester.pumpAndSettle();
    }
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
  });

  testWidgets('a finished profile is skipped on the next sign-in', (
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
    expect(find.text('Hey there, foodie! 👋'), findsOneWidget);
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
