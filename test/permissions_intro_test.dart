import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/main.dart';
import 'package:dishcrave_flutter/permissions.dart';
import 'package:dishcrave_flutter/permissions_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dishcrave_flow_test.dart';

class FakePermissions implements DishcravePermissions {
  final requested = <AppPermission>[];
  var openedSettings = 0;
  var next = PermissionAccess.denied;
  final statuses = <AppPermission, PermissionAccess>{};

  @override
  Future<PermissionAccess> status(AppPermission permission) async =>
      statuses[permission] ??
      (permission == AppPermission.photos
          ? PermissionAccess.picker
          : PermissionAccess.unknown);

  @override
  Future<PermissionAccess> request(AppPermission permission) async {
    requested.add(permission);
    return statuses[permission] = next;
  }

  @override
  Future<void> openSettings() async {
    openedSettings += 1;
  }
}

void main() {
  final original = DishcravePermissions.instance;
  late FakePermissions fake;

  setUp(() {
    fake = FakePermissions();
    DishcravePermissions.instance = fake;
  });
  tearDown(() {
    DishcravePermissions.instance = original;
  });

  testWidgets('first launch explains permissions once and skip continues', (
    tester,
  ) async {
    await launch(tester, preferences: {'permissions.introSeen': false});
    expect(find.text('Let\'s Make Dishcrave Even Better! 🍔✨'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('permissions-later')));
    await tester.pumpAndSettle();
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
    expect(fake.requested, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(DishcraveApp(auth: FakeAuth()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Let\'s Make Dishcrave Even Better! 🍔✨'), findsNothing);
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
  });

  testWidgets('declining selected permissions does not block onboarding', (
    tester,
  ) async {
    await launch(tester, preferences: {'permissions.introSeen': false});
    for (final key in [
      'permission-notifications',
      'permission-photos',
      'permission-camera',
    ]) {
      final finder = find.byKey(ValueKey(key));
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('permissions-setup')));
    await tester.pumpAndSettle();
    expect(fake.requested, [AppPermission.notifications, AppPermission.camera]);
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
  });

  testWidgets('a permanent denial opens Settings and still continues', (
    tester,
  ) async {
    fake.next = PermissionAccess.permanent;
    await launch(tester, preferences: {'permissions.introSeen': false});
    final camera = find.byKey(const ValueKey('permission-camera'));
    await tester.ensureVisible(camera);
    await tester.tap(camera);
    await tester.tap(find.byKey(const ValueKey('permissions-setup')));
    await tester.pumpAndSettle();
    expect(fake.openedSettings, 1);
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
  });

  testWidgets('settings shows status and refreshes after returning', (
    tester,
  ) async {
    fake.statuses[AppPermission.notifications] = PermissionAccess.permanent;
    fake.statuses[AppPermission.photos] = PermissionAccess.picker;
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PermissionsSettings(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Off in Settings'), findsOneWidget);
    expect(find.textContaining('System picker'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    expect(fake.openedSettings, 1);

    fake.statuses[AppPermission.notifications] = PermissionAccess.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('Allowed'), findsOneWidget);
  });
}
