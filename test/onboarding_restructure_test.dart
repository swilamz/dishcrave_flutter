import 'package:dishcrave_flutter/main.dart';
import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_setup.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart';

void main() {
  testWidgets(
    'introduction saves its slide and completion independently of signup',
    (tester) async {
      await launch(tester);
      final pages = find.byType(PageView);
      await tester.drag(pages, const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getInt(
          'social.introductionPage',
        ),
        1,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(DishcraveApp(auth: FakeAuth()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Every plate\nhas a story.'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Create an account'), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getBool('social.onboarding'),
        isTrue,
      );
    },
  );

  for (final kind in ['reviewer', 'business']) {
    testWidgets(
      '$kind old completion resumes permissions, saves review and restores welcome',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        stubPermissions();
        final store = SocialStore();
        await store.load();
        store.profilePending = true;
        store.profileUserId = 'qa';
        store.draft = ProfileDraft()
          ..displayName = 'QA Foodie'
          ..handle = 'qa.foodie'
          ..kind = kind
          ..step = 7
          ..businessName = 'QA Restaurant'
          ..businessHandle = 'qa.restaurant'
          ..bio = 'Preserved biography'
          ..cuisines = ['Egyptian'];
        Widget host() => SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ProfileSetupFlow(
              onEnterApp: (_) async => true,
              onLeave: () async {},
            ),
          ),
        );
        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('permissions-continue')),
          findsOneWidget,
        );
        expect(
          find.text("Let's give your taste some personality ✨"),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('setup-skip')), findsNothing);
        expect(find.byKey(const ValueKey('setup-next')), findsNothing);
        final action = find.byKey(const ValueKey('permissions-optional'));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text("You're All Set!"), findsOneWidget);
        expect(store.profileComplete, isFalse);
        expect(store.draft.permissionsReviewed, isTrue);
        expect(store.draft.stage, 'welcome');
        expect(store.draft.bio, 'Preserved biography');
        await tester.pumpWidget(const SizedBox());
        final restored = SocialStore();
        await restored.load();
        expect(restored.draft.stage, 'welcome');
        expect(restored.draft.permissionsReviewed, isTrue);
        expect(restored.draft.cuisines, ['Egyptian']);
        restored.dispose();
        store.dispose();
      },
    );
  }

  testWidgets(
    'a draft on the deleted identity page resumes taste, keeping identity data',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      store.draft = ProfileDraft()
        ..kind = 'reviewer'
        ..step = 2
        ..bio = 'Keep this';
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
      expect(find.text('What makes your taste buds dance? 🌮'), findsOneWidget);
      expect(store.draft.bio, 'Keep this');
      expect(
        find.text("Let's give your taste some personality ✨"),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );

  test(
    'new flow completion cannot bypass the permission review step',
    () async {
      final store = SocialStore();
      store.draft.flowVersion = 2;
      expect(await store.finishProfile(), isFalse);
      expect(store.profileComplete, isFalse);
      store.dispose();
    },
  );

  for (final lang in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'permissions is immediately before completion $lang $brightness',
        (tester) async {
          stubPermissions();
          SharedPreferences.setMockInitialValues({});
          final store = SocialStore();
          await store.load();
          store.draft = ProfileDraft()
            ..kind = 'reviewer'
            ..flowVersion = 2
            ..stage = 'permissions';
          final app = SocialScope(
            store: store,
            child: MaterialApp(
              locale: Locale(lang),
              theme: dishcraveTheme(brightness),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: ProfileSetupFlow(
                onEnterApp: (_) async => true,
                onLeave: () async {},
              ),
            ),
          );
          await tester.pumpWidget(app);
          await tester.pumpAndSettle();
          final action = find.byKey(const ValueKey('permissions-optional'));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          await tester.tap(action);
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(ProfileSetupFlow)),
          );
          expect(find.text(l.onboardingAllSet), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('setup-back')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('permissions-continue')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          store.dispose();
        },
      );
    }
  }
}
