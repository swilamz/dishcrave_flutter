import 'dart:async';

import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/main.dart';
import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_remote.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart';

class GateDirectory implements ProfileDirectory {
  GateDirectory({this.failure, this.gate});

  final Exception? failure;
  final Completer<void>? gate;
  int completions = 0;
  bool completedWhileVisible = false;

  @override
  Future<ProfileRecord?> load(String userId) async => null;

  @override
  Future<bool> isHandleAvailable(String handle) async => true;

  @override
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  }) async {
    if (!profileComplete) return;
    completions += 1;
    final pending = gate;
    if (pending != null) await pending.future;
    final error = failure;
    if (error != null) throw error;
  }
}

Future<SocialStore> openSetup(
  WidgetTester tester,
  ProfileDirectory directory,
) async {
  stubPermissions();
  SharedPreferences.setMockInitialValues({
    'permissions.introSeen': true,
    'social.onboarding': true,
  });
  final auth = FakeAuth()
    ..session = const AuthSession('test', 'Test food lover');
  final store = SocialStore(directory: directory);
  await store.load();
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(store.dispose);
  await tester.pumpWidget(DishcraveApp(auth: auth, store: store));
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('a failed finish stays on welcome and keeps the draft', (
    tester,
  ) async {
    final directory = GateDirectory(
      failure: ProfileApiException(
        method: 'POST',
        path: '/v1/me/onboarding/complete',
        statusCode: 503,
        message: 'Dishcrave cannot verify your account right now.',
      ),
    );
    final store = await openSetup(tester, directory);
    await finishReviewerSetup(tester);

    expect(find.text("You're All Set!"), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Home')), findsNothing);
    expect(
      find.text('Dishcrave cannot verify your account right now.'),
      findsWidgets,
    );
    expect(store.profileComplete, isFalse);
    expect(store.draft.displayName, 'Test food lover');
    expect(directory.completions, 1);

    await tester.tap(find.text('Let\'s explore 🍔'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Home')), findsNothing);
    expect(store.profileComplete, isFalse);
    expect(directory.completions, 2);
  });

  testWidgets('home stays hidden until onboarding is confirmed', (
    tester,
  ) async {
    final gate = Completer<void>();
    final directory = GateDirectory(gate: gate);
    final store = await openSetup(tester, directory);
    await tester.tap(find.byKey(const ValueKey('setup-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-reviewer')));
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('Let\'s explore 🍔'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("You're All Set!"), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Home')), findsNothing);
    expect(store.profileComplete, isFalse);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('nav-Home')), findsOneWidget);
    expect(find.text("You're All Set!"), findsNothing);
    expect(store.profileComplete, isTrue);
    expect(directory.completions, 1);
  });
}
