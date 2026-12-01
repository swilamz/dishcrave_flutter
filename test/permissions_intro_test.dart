import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/permissions.dart';
import 'package:dishcrave_flutter/permissions_intro.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dishcrave_flow_test.dart';

class FakePermissions implements DishcravePermissions {
  final requested = <AppPermission>[];
  int openedSettings = 0, statusCalls = 0;
  var next = PermissionAccess.granted;
  Completer<void>? pendingRequest;
  final statuses = <AppPermission, PermissionAccess>{};
  @override
  Future<PermissionAccess> status(AppPermission p) async {
    statusCalls++;
    return statuses[p] ??
        (p == AppPermission.photos
            ? PermissionAccess.picker
            : PermissionAccess.unknown);
  }

  @override
  Future<PermissionAccess> request(AppPermission p) async {
    requested.add(p);
    await pendingRequest?.future;
    return statuses[p] = p == AppPermission.photos
        ? PermissionAccess.picker
        : next;
  }

  @override
  Future<void> openSettings() async {
    openedSettings++;
  }
}

Widget host(
  Widget child, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
  double scale = 1,
  TargetPlatform? platform,
}) => MaterialApp(
  locale: Locale(locale),
  theme: dishcraveTheme(brightness).copyWith(platform: platform),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: child,
);

void main() {
  test('strict authorization gate stays false at zero, one and two grants', () {
    final state = <AppPermission, PermissionAccess>{};
    expect(allPermissionsAuthorized(state), isFalse);
    for (var i = 0; i < 3; i++) {
      state[AppPermission.values[i]] = PermissionAccess.granted;
      expect(allPermissionsAuthorized(state), i == 2);
    }
    state[AppPermission.photos] = PermissionAccess.limited;
    state[AppPermission.notifications] = PermissionAccess.provisional;
    expect(allPermissionsAuthorized(state), isTrue);
    state[AppPermission.photos] = PermissionAccess.picker;
    expect(allPermissionsAuthorized(state), isFalse); // Never a library grant.
  });

  testWidgets('intro photos appear first without any permission requests', (
    tester,
  ) async {
    final service = FakePermissions(), old = DishcravePermissions.instance;
    DishcravePermissions.instance = service;
    addTearDown(() => DishcravePermissions.instance = old);
    await launch(tester, preferences: {'permissions.introSeen': false});
    expect(find.text('A world worth\ntasting.'), findsOneWidget);
    expect(find.byType(PermissionsIntro), findsNothing);
    expect(service.requested, isEmpty);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);
    expect(find.byType(PermissionsIntro), findsNothing);
  });

  testWidgets(
    'real status controls Continue, denial persists, Settings refreshes',
    (tester) async {
      final fake = FakePermissions();
      var finishes = 0;
      await tester.pumpWidget(
        host(
          PermissionsIntro(
            service: fake,
            onFinished: () async {
              finishes++;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('permissions-continue'));
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('permission-notifications')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      final camera = find.byKey(const ValueKey('permission-camera'));
      await tester.ensureVisible(camera);
      fake.next = PermissionAccess.denied;
      await tester.tap(camera);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(camera).value, isFalse);
      expect(finishes, 0);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      fake.statuses[AppPermission.camera] = PermissionAccess.permanent;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.tap(camera);
      await tester.pumpAndSettle();
      expect(fake.openedSettings, 1);
      fake.statuses[AppPermission.camera] = PermissionAccess.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(camera).value, isTrue);
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(finishes, 1);
    },
  );

  testWidgets('optional access is explicit and never records a fake grant', (
    tester,
  ) async {
    final fake = FakePermissions()
      ..statuses[AppPermission.camera] = PermissionAccess.restricted;
    var finishes = 0;
    await tester.pumpWidget(
      host(
        PermissionsIntro(
          service: fake,
          onFinished: () async {
            finishes++;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('permission-camera')))
          .onChanged,
      isNull,
    );
    final optional = find.byKey(const ValueKey('permissions-optional'));
    await tester.ensureVisible(optional);
    await tester.tap(optional);
    await tester.pumpAndSettle();
    expect(finishes, 1);
    expect(fake.requested, isEmpty);
    expect(fake.statuses[AppPermission.camera], PermissionAccess.restricted);
  });

  testWidgets('permission switch stays mounted during the OS request', (
    tester,
  ) async {
    final fake = FakePermissions()..pendingRequest = Completer<void>();
    await tester.pumpWidget(
      host(
        PermissionsIntro(service: fake, onFinished: null),
        platform: TargetPlatform.iOS,
      ),
    );
    await tester.pumpAndSettle();
    final notifications = find.byKey(
      const ValueKey('permission-notifications'),
    );
    final original = tester.element(notifications);
    await tester.tap(notifications);
    await tester.pump();
    expect(tester.element(notifications), same(original));
    expect(tester.widget<Switch>(notifications).value, isFalse);
    expect(tester.widget<Switch>(notifications).onChanged, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    fake.pendingRequest!.complete();
    await tester.pumpAndSettle();
    expect(tester.element(notifications), same(original));
    expect(tester.widget<Switch>(notifications).value, isTrue);
    expect(tester.widget<Switch>(notifications).onChanged, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(fake.requested, [AppPermission.notifications]);
  });

  test(
    'controller disposes safely and reports unavailable without grants',
    () async {
      final fake = FakePermissions()
        ..statuses[AppPermission.camera] = PermissionAccess.unavailable;
      final c = PermissionController(fake);
      await c.refresh();
      expect(c.ready, isFalse);
      await c.request(AppPermission.camera);
      expect(fake.requested, isEmpty);
      c.dispose();
      await c.refresh();
    },
  );

  test(
    'native mapping keeps limited and provisional authorization distinct',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        ChannelDishcravePermissions.channel,
        (call) async => (call.arguments as Map)['kind'] == 'photos'
            ? 'limited'
            : 'provisional',
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          ChannelDishcravePermissions.channel,
          null,
        ),
      );
      final service = ChannelDishcravePermissions();
      expect(
        await service.status(AppPermission.photos),
        PermissionAccess.limited,
      );
      expect(
        await service.status(AppPermission.notifications),
        PermissionAccess.provisional,
      );
    },
  );

  for (final lang in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'permission rows fit 320px with large text $lang $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final fake = FakePermissions();
          await tester.pumpWidget(
            host(
              PermissionsIntro(service: fake, onFinished: () async {}),
              locale: lang,
              brightness: brightness,
              scale: 1.5,
              platform: TargetPlatform.iOS,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(Switch), findsWidgets);
          expect(find.byType(CupertinoSwitch), findsNothing);
          final photos = find.byKey(const ValueKey('permission-photos'));
          await tester.ensureVisible(photos);
          await tester.tap(photos);
          await tester.pumpAndSettle();
          expect(fake.requested, [AppPermission.photos]);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
