import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/main.dart';
import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_remote.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart';

class _Directory implements ProfileDirectory {
  _Directory(this.record, {this.fail = false});
  ProfileRecord? record;
  bool fail;
  int writes = 0;
  bool conflict = false;
  int loads = 0;

  @override
  Future<bool> isHandleAvailable(String handle) async => true;

  @override
  Future<ProfileRecord?> load(String userId) async {
    loads++;
    if (fail) throw Exception('socket');
    return record;
  }

  @override
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  }) async {
    writes++;
    if (conflict) {
      throw ProfileApiException(
        message: 'Username taken',
        method: 'PUT',
        path: '/v1/profile',
        statusCode: 409,
      );
    }
  }
}

ProfileRecord _record({
  required bool complete,
  required String kind,
  required String name,
}) {
  final draft = ProfileDraft()
    ..displayName = name
    ..kind = kind;
  return ProfileRecord(
    draft: draft,
    profileComplete: complete,
    accountKind: kind,
    displayName: name,
    handle: name.toLowerCase(),
  );
}

void main() {
  test('only confirmed server absence permits new profile setup', () {
    for (final cached in [true, false]) {
      for (final pending in [true, false]) {
        ProfileRecord? read() => FirestoreProfileDirectory.decodeProfile(
          null,
          fromCache: cached,
          pendingWrites: pending,
        );
        if (cached || pending) {
          expect(read, throwsStateError);
        } else {
          expect(read(), isNull);
        }
      }
    }
  });
  test('draft suggestions stay private and never replace a claimed handle', () {
    ProfileRecord read(String role, bool complete) =>
        FirestoreProfileDirectory.decodeProfile(
          {
            'accountKind': role,
            'profileComplete': complete,
            'handle': complete && role == 'reviewer' ? 'owned' : '',
            'draft': {'proposedHandle': 'suggestion', 'handle': 'untrusted'},
          },
          fromCache: false,
          pendingWrites: false,
        )!;
    expect(read('reviewer', false).draft.handle, 'suggestion');
    expect(read('reviewer', true).draft.handle, 'owned');
    expect(read('business', true).draft.handle, isEmpty);
  });

  testWidgets('guest sign-in is not offered', (tester) async {
    await launch(tester, preferences: {'social.onboarding': true});
    expect(find.text('Continue as guest'), findsNothing);
    expect(find.textContaining('local preview'), findsNothing);
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('a restored session loads the remote profile', (tester) async {
    SharedPreferences.setMockInitialValues({'permissions.introSeen': true});
    final directory = _Directory(
      _record(complete: true, kind: 'reviewer', name: 'Nour'),
    );
    final auth = FakeAuth()
      ..session = const AuthSession('uid-nour', 'Nour', provider: 'google');
    final store = SocialStore(directory: directory);
    await tester.pumpWidget(
      DishcraveApp(auth: auth, directory: directory, store: store),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(directory.loads, 1);
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    expect(find.text('Nour'), findsWidgets);
    expect(find.text('Scan Menu with AI · For Owners'), findsNothing);
    expect(find.text('Scan a Menu with AI'), findsNothing);
  });

  test(
    'a failed profile load preserves local completion and blocks setup',
    () async {
      SharedPreferences.setMockInitialValues({
        'social.state': '{"name":"Old","handle":"old","bio":"","avatar":"","profileComplete":true,"profilePending":false,"profileUserId":"uid","accountKind":"reviewer","draft":{}}',
      });
      final store = SocialStore(directory: _Directory(null, fail: true));
      await store.load();
      expect(store.profileComplete, isTrue);
      await store.beginProfile(userId: 'uid', suggestedName: 'Old');
      expect(store.profileComplete, isTrue);
      expect(store.profilePending, isFalse);
      expect(store.error, contains('lost the connection'));
      store.dispose();
    },
  );

  test('failed read blocks all saves until a successful retry', () async {
    final api = _Directory(null, fail: true);
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore(directory: api);
    await store.load();
    await store.beginProfile(userId: 'uid', suggestedName: 'Old');
    await store.saveDraft();
    await store.saveProfileDetails();
    await store.updateProfile('New', 'newname', '', '');
    await store.finishProfile();
    expect(api.writes, 0);
    api.fail = false;
    await store.beginProfile(userId: 'uid', suggestedName: 'New');
    expect(store.profilePending, isTrue);
    expect(api.writes, 1);
    api.fail = true;
    await store.beginProfile(userId: 'uid', suggestedName: 'New');
    expect(await store.saveDraft(), isFalse);
    expect(api.writes, 1);
    store.dispose();
  });

  for (final action in ['Retry', 'Sign out']) {
    testWidgets('failed restore offers $action', (tester) async {
      SharedPreferences.setMockInitialValues({
        'permissions.introSeen': true,
        'social.onboarding': true,
      });
      final api = _Directory(
        _record(complete: true, kind: 'reviewer', name: 'Nour'),
        fail: true,
      );
      final auth = FakeAuth()
        ..session = const AuthSession('uid', 'Nour', provider: 'google');
      await tester.pumpWidget(
        DishcraveApp(
          auth: auth,
          directory: api,
          store: SocialStore(directory: api),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(action), findsOneWidget);
      api.fail = false;
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      if (action == 'Retry') {
        expect(api.loads, 2);
        expect(find.byKey(const ValueKey('nav-Profile')), findsOneWidget);
      } else {
        expect(auth.session, isNull);
      }
      expect(api.writes, 0);
    });
  }

  test(
    'a rejected rename never replaces the existing username on device',
    () async {
      SharedPreferences.setMockInitialValues({});
      final api = _Directory(
        _record(complete: true, kind: 'reviewer', name: 'Nour'),
      )..conflict = true;
      final store = SocialStore(directory: api);
      await store.load();
      await store.beginProfile(userId: 'uid', suggestedName: 'Nour');
      expect(await store.updateProfile('Nour', 'taken', '', ''), isFalse);
      expect(store.handle, 'nour');
      expect(store.error, 'Username taken');
      final restored = SocialStore();
      await restored.load();
      expect(restored.handle, 'nour');
      store.dispose();
      restored.dispose();
    },
  );

  test('switching accounts clears the previous profile', () async {
    final store = SocialStore(
      directory: _Directory(
        _record(complete: true, kind: 'business', name: 'Kitchen'),
      ),
    );
    await store.beginProfile(userId: 'owner', suggestedName: 'Kitchen');
    final next = SocialStore(
      directory: _Directory(
        _record(complete: false, kind: 'reviewer', name: 'Guest'),
      ),
    );
    next.profileUserId = 'owner';
    next.name = 'Kitchen';
    next.ownPosts.add(
      FoodPost(
        id: 'secret',
        author: 'owner',
        media: 'assets/food/pasta.jpg',
        caption: 'Private',
        category: 'Pasta',
      ),
    );
    await next.beginProfile(userId: 'diner', suggestedName: 'Guest');
    expect(next.name, 'Guest');
    expect(next.accountKind, 'reviewer');
    expect(next.profileComplete, isFalse);
    expect(next.ownPosts, isEmpty);
    store.dispose();
    next.dispose();
  });

  testWidgets('profile menu confirms before signing out', (tester) async {
    await launchSignedIn(tester);
    await tester.tap(find.byKey(const ValueKey('nav-Profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-menu')));
    await tester.pumpAndSettle();
    expect(find.text('About this preview'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('menu-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Permissions'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-signout')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out of Dishcrave?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Profile')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-signout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('tapping Home again returns to the top', (tester) async {
    await launchSignedIn(tester);
    final state = tester.state<HomeFeedState>(find.byType(HomeFeed));
    state.scroll.jumpTo(240);
    await tester.pump();
    expect(state.scroll.offset, 240);
    await tester.tap(find.byKey(const ValueKey('nav-Home')));
    await tester.pumpAndSettle();
    expect(state.scroll.offset, 0);
  });
}
