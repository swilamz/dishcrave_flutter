import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/main.dart';
import 'package:dishcrave_flutter/profile_remote.dart';
import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/permissions.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/social_models.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TestPermissions implements DishcravePermissions {
  @override
  Future<PermissionAccess> status(AppPermission p) async =>
      p == AppPermission.photos
      ? PermissionAccess.picker
      : PermissionAccess.unavailable;
  @override
  Future<PermissionAccess> request(AppPermission p) => status(p);
  @override
  Future<void> openSettings() async {}
}

void stubPermissions() {
  if (DishcravePermissions.instance is ChannelDishcravePermissions) {
    final previous = DishcravePermissions.instance;
    DishcravePermissions.instance = TestPermissions();
    addTearDown(() => DishcravePermissions.instance = previous);
  }
}

class FakeAuth implements AuthRepository {
  AuthSession? session;
  @override
  Future<AuthSession?> restore() async => session;
  @override
  Future<AuthSession> login(String email, String password) async =>
      session = const AuthSession('test', 'Test food lover');
  @override
  Future<AuthSession> register(
    String name,
    String email,
    String password,
  ) async => session = AuthSession('test', name);
  @override
  Future<AuthSession> signInWithGoogle() async => session = const AuthSession(
    'google',
    'Google food lover',
    provider: 'google',
  );
  @override
  Future<AuthSession> signInWithApple() async => session = const AuthSession(
    'apple',
    'Apple food lover',
    provider: 'apple',
  );
  @override
  Future<void> resetPassword(String email) async {}
  @override
  Future<AuthSession?> sendPhoneCode(String phone) async => null;
  @override
  Future<AuthSession> verifyPhoneCode(String phone, String code) async =>
      session = const AuthSession('test-phone', 'Phone food lover');
  @override
  Future<void> signOut() async {
    session = null;
  }
}

Future<void> selectSetupRole(WidgetTester tester, String role) async {
  await tester.tap(find.byKey(ValueKey('kind-$role')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('setup-next')));
  await tester.pumpAndSettle();
}

Future<void> finishReviewerSetup(WidgetTester tester) async {
  await selectSetupRole(tester, 'reviewer');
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
  await tester.tap(find.byKey(const ValueKey('setup-next')));
  await tester.pumpAndSettle();
}

Future<void> launch(
  WidgetTester tester, {
  Map<String, Object> preferences = const {},
  Size size = const Size(402, 874),
  AuthRepository? auth,
  ProfileDirectory? directory,
}) async {
  stubPermissions();
  SharedPreferences.setMockInitialValues({
    'permissions.introSeen': true,
    ...preferences,
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    DishcraveApp(
      auth: auth,
      store: SocialStore(demoContent: true, directory: directory),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

Future<void> launchSignedIn(
  WidgetTester tester, {
  Size size = const Size(402, 874),
  String role = 'reviewer',
}) {
  final auth = FakeAuth()
    ..session = const AuthSession('test', 'Test food lover');
  return launch(
    tester,
    size: size,
    auth: auth,
    preferences: {
      'social.onboarding': true,
      'social.state': jsonEncode({
        'name': 'Test food lover',
        'handle': 'test.table',
        'bio': 'Hungry',
        'avatar': '',
        'profileComplete': true,
        'profilePending': false,
        'profileUserId': 'test',
        'accountKind': role,
        'draft': {'kind': role},
      }),
    },
  );
}

void main() {
  test('social actions and legacy saved restaurants survive restart', () async {
    SharedPreferences.setMockInitialValues({
      'savedRestaurants': ['0', '2'],
    });
    final first = SocialStore();
    await first.load();
    expect(first.savedRestaurants, {0, 2});
    await first.finishOnboarding();
    first.toggle(first.liked, 'pasta');
    first.toggle(first.savedPosts, 'pasta');
    first.toggle(first.following, 'maya');
    first.comment(seedPosts.first, 'Looks delicious!');
    first.review(0, 'Try the pasta', 5);
    first.updateProfile('Amina', 'amina.eats', 'Always hungry', '');
    await first.publish(
      FoodPost(
        id: 'own',
        author: 'me',
        media: 'assets/food/pasta.jpg',
        caption: 'A lovely lunch',
        category: 'Pasta',
        local: true,
      ),
    );
    await first.persist();
    final restored = SocialStore();
    await restored.load();
    expect(restored.onboardingDone, true);
    expect(restored.onboardingDone, true);
    expect(restored.name, 'Amina');
    expect(restored.liked, contains('pasta'));
    expect(restored.following, contains('maya'));
    expect(restored.savedPosts, contains('pasta'));
    expect(restored.comments['pasta'], ['Looks delicious!']);
    expect(restored.ownPosts.single.caption, 'A lovely lunch');
    expect(restored.reviews['0']!.single['rating'], 5);
    await restored.signOut();
    final loggedOut = SocialStore();
    await loggedOut.load();
    expect(loggedOut.profileUserId, isNull);
    expect(loggedOut.name, 'Food lover');
    expect(loggedOut.onboardingDone, true);
    first.dispose();
    restored.dispose();
    loggedOut.dispose();
  });
  testWidgets('first launch supports swiping and skip persists completion', (
    tester,
  ) async {
    await launch(tester);
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('Every plate\nhas a story.'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('social.onboarding'), true);
  });
  testWidgets('all onboarding pages continue into welcome on compact phone', (
    tester,
  ) async {
    await launch(tester, size: const Size(320, 568));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Find my table'));
    await tester.pumpAndSettle();
    expect(find.text('Good food.\nBetter together.'), findsOneWidget);
  });
  testWidgets(
    'returning unauthenticated user skips onboarding and validates login',
    (tester) async {
      await launch(tester, preferences: {'social.onboarding': true});
      await tester.ensureVisible(find.text('Log in'));
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();
      expect(find.text(UnconfiguredAuthRepository.message), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-Home')), findsNothing);
    },
  );
  testWidgets('configured authentication registers then restores session', (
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
    expect(find.byKey(const ValueKey('kind-reviewer')), findsOneWidget);
    await finishReviewerSetup(tester);
    expect(find.byKey(const ValueKey('nav-Home')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      DishcraveApp(auth: auth, store: SocialStore(demoContent: true)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Home')), findsOneWidget);
  });
  testWidgets('preview feed likes saves follows and comments work', (
    tester,
  ) async {
    await launchSignedIn(tester);
    await tester.tap(find.byTooltip('Like post').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unlike post'), findsOneWidget);
    await tester.tap(find.byTooltip('Save post').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unsave post'), findsOneWidget);
    await tester.tap(find.text('Follow').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Comment on post').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Add a comment…'),
      'Love this!',
    );
    await tester.tap(find.byTooltip('Send comment'));
    await tester.pumpAndSettle();
    expect(find.text('Love this!'), findsOneWidget);
    await tester.tapAt(const Offset(20, 70));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta Lab'), findsNothing); // Fictional tags are hidden.
  });
  testWidgets('all destinations render at compact and tablet widths', (
    tester,
  ) async {
    for (final size in [const Size(320, 568), const Size(834, 1194)]) {
      await launchSignedIn(tester, size: size);
      for (final tab in ['Explore', 'Create', 'Activity', 'Profile', 'Home']) {
        await tester.tap(find.byKey(ValueKey('nav-$tab')));
        await tester.pumpAndSettle();
        if (tab == 'Create') {
          await tester.tap(find.text('Create food post'));
          await tester.pumpAndSettle();
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
  testWidgets(
    'photo selection preview and publishing create a persistent post',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var published = false;
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: CreateScreen(
                mediaPicker: (_) async => [
                  const PostMedia('assets/food/pizza.jpg'),
                ],
                onPublished: () => published = true,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose media'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Your story'),
        'Pizza with friends',
      );
      await tester.scrollUntilVisible(
        find.text('Preview post'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      expect(find.text('One last look'), findsOneWidget);
      await tester.ensureVisible(find.text('Publish story'));
      await tester.tap(find.text('Publish story'));
      await tester.pumpAndSettle();
      expect(published, true);
      expect(store.ownPosts.single.caption, 'Pizza with friends');
      final restored = SocialStore();
      await restored.load();
      expect(restored.ownPosts.single.media, 'assets/food/pizza.jpg');
      expect(restored.activity.single['type'], 'published');
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      restored.dispose();
    },
  );
}
