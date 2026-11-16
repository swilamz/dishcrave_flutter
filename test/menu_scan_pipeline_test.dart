import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_menu.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/menu_scan_service.dart';
import 'package:dishcrave_flutter/menu_scan_draft.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/menu_scanner.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/menu_fakes.dart';

class FakeScanService implements MenuScanService {
  List<String>? pages;
  int calls = 0;
  bool fail = false;
  Completer<MenuScanResult>? pending;
  @override
  Future<MenuScanResult> analyze({
    required String restaurantId,
    required String uid,
    required List<String> paths,
    required String requestId,
    void Function(double)? onUpload,
  }) async {
    calls++;
    pages = List.of(paths);
    if (fail) {
      throw const MediaFailure('unconfigured', code: 'menu_ai_unconfigured');
    }
    if (pending != null) return pending!.future;
    return const MenuScanResult([
      BusinessMenuItem(
        id: 'scan-item',
        name: 'V60 Ethiopia',
        priceCents: null,
        currency: null,
        sourcePage: 1,
        sourceText: 'V60 Ethiopia [price unreadable]',
        reviewStatus: 'pending',
      ),
    ]);
  }
}

Future<void> mount(
  WidgetTester tester,
  FakeScanService scanner,
  MenuTestDraftStore draft, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(320, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = SocialStore()
    ..profileUserId = 'owner'
    ..accountKind = 'business';
  addTearDown(store.dispose);
  var page = 0;
  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(language),
        theme: dishcraveTheme(brightness),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MenuScannerScreen(
          restaurantId: 'restaurant',
          repository: MenuMemoryRepository(),
          scanner: scanner,
          drafts: draft,
          pickImage: (_) async =>
              page++ == 0 ? 'assets/food/pasta.jpg' : 'assets/food/coffee.jpg',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('removed draft pages are pruned without deleting original or referenced images', () async {
    SharedPreferences.setMockInitialValues({});
    final root = await Directory.systemTemp.createTemp('menu-draft');
    addTearDown(() => root.delete(recursive: true));
    final owned = await Directory('${root.path}/owned').create();
    final original = await File('${root.path}/original.jpg')
        .writeAsBytes([1, 2, 3]);
    final store = MenuScanDraftStore(directory: () async => owned);
    final kept = await store.keepPage(original.path);
    await store.save('a', 'cafe', {
      'pages': [kept, original.path],
    });
    await store.save('a', 'cafe', {
      'pages': <String>[],
      'sources': {'item': kept},
    });
    expect(await File(kept).exists(), true);
    expect(await original.exists(), true);
    await store.save('a', 'cafe', {
      'pages': <String>[],
      'sources': <String, String>{},
    });
    expect(await File(kept).exists(), false);
    expect(await original.exists(), true);
  });

  test('draft data survives a new store instance and is isolated by account and restaurant', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MenuScanDraftStore();
    final record = {
      'revision': 7,
      'pages': <String>[],
      'items': [
        const BusinessMenuItem(
          id: 'latte',
          name: 'Latte',
          priceCents: null,
          reviewStatus: 'pending',
        ).toJson(),
      ],
      'selected': <String>[],
    };
    await store.save('owner', 'cafe', record);
    final restored = await MenuScanDraftStore().load('owner', 'cafe');
    expect(restored!['revision'], 7);
    expect(restored['items'][0]['priceCents'], isNull);
    expect(await store.load('other', 'cafe'), isNull);
    expect(await store.load('owner', 'other'), isNull);
    await store.clear('owner', 'cafe');
    expect(await store.load('owner', 'cafe'), isNull);
  });
  testWidgets(
    'account switch dismisses a private item editor and prevents old account edits',
    (tester) async {
      await mount(tester, FakeScanService(), MenuTestDraftStore());
      final context = tester.element(find.byType(MenuScannerScreen));
      final l = AppLocalizations.of(context), store = SocialScope.of(context);
      await tester.tap(find.text(l.ui2));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('menu-item-name')),
        'Private draft',
      );
      store.profileUserId = 'other';
      store.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Private draft'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(l.msOwnersOnly), findsOneWidget);
    },
  );
  testWidgets(
    'stale recovered drafts cannot overwrite a newer restaurant menu',
    (tester) async {
      final draft = MenuTestDraftStore()
        ..draft = {
          'revision': 99,
          'items': [
            const BusinessMenuItem(
              id: 'old-draft',
              name: 'Old draft',
              priceCents: 1200,
            ).toJson(),
          ],
          'selected': ['old-draft'],
          'pages': <String>[],
        };
      await mount(tester, FakeScanService(), draft);
      final l = AppLocalizations.of(
        tester.element(find.byType(MenuScannerScreen)),
      );
      expect(find.text(l.scanDraftChanged), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('save-business-menu')),
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Old draft'), findsOneWidget);
    },
  );

  test('invalid structured response is rejected atomically; unknown prices never become zero', () {
    expect(
      () => MenuScanResult.parse({
        'items': [
          {'id': 'x', 'name': 'Latte', 'priceCents': 'free', 'currency': 'EGP'},
        ],
      }),
      throwsFormatException,
    );
    final result = MenuScanResult.parse({
      'items': [
        {
          'id': 'x',
          'name': 'V60',
          'priceCents': null,
          'currency': null,
          'reviewStatus': 'approved',
        },
      ],
    });
    expect(result.items.single.priceCents, isNull);
    expect(result.items.single.reviewStatus, 'pending');
    expect(
      () => MenuScanResult.parse({
        'items': [result.items.single.toJson(), result.items.single.toJson()],
      }),
      throwsFormatException,
    );
  });
  test('cloud scan preserves Firebase headers, source order and stable upload retry', () async {
    final dir = await Directory.systemTemp.createTemp('menu-client');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/page.jpg').writeAsBytes([1, 2, 3]);
    var uploads = 0, scans = 0;
    final transport = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer test-token');
      if (request.url.path == '/v1/media/upload') {
        uploads++;
        return http.Response(
          jsonEncode({
            'mediaId': 'bc9f3e22-aa85-45b7-821c-7d95f831f444',
            'mediaType': 'image',
          }),
          201,
        );
      }
      scans++;
      expect(request.url.path, '/v1/business/restaurants/restaurant/menu/scan');
      expect(jsonDecode(request.body)['mediaIds'], [
        'bc9f3e22-aa85-45b7-821c-7d95f831f444',
      ]);
      return http.Response(jsonEncode({'items': [], 'warnings': []}), 200);
    });
    final service = CloudMenuScanService(
      client: LocalMediaClient(
        baseUrl: 'https://team.example',
        token: () async => 'test-token',
        userId: () => 'owner',
        client: transport,
        uploadClient: () => MockClient((req) async {
          expect(req.headers['authorization'], 'Bearer test-token');
          uploads++;
          return http.Response(
            jsonEncode({
              'mediaId': 'bc9f3e22-aa85-45b7-821c-7d95f831f444',
              'mediaType': 'image',
            }),
            201,
          );
        }),
      ),
    );
    for (var i = 0; i < 2; i++) {
      await service.analyze(
        restaurantId: 'restaurant',
        uid: 'owner',
        paths: [file.path],
        requestId: 'stable-request',
      );
    }
    expect(uploads, 1);
    expect(scans, 2);
    await expectLater(
      service.analyze(
        restaurantId: 'restaurant',
        uid: 'other',
        paths: [file.path],
        requestId: 'other-request',
      ),
      throwsA(isA<MediaFailure>()),
    );
  });
  for (final lang in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'multi-page capture and explicit review approval $lang $brightness',
        (tester) async {
          final service = FakeScanService(), draft = MenuTestDraftStore();
          await mount(
            tester,
            service,
            draft,
            language: lang,
            brightness: brightness,
          );
          final l = AppLocalizations.of(
            tester.element(find.byType(MenuScannerScreen)),
          );
          for (var i = 0; i < 2; i++) {
            await tester.ensureVisible(find.text(l.ui14));
            await tester.tap(find.text(l.ui14));
            await tester.pumpAndSettle();
          }
          expect(service.calls, 0);
          expect(draft.draft!['pages'], hasLength(2));
          await tester.tap(find.byTooltip(l.scanMoveEarlier).last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const ValueKey('analyze-menu')),
          );
          await tester.tap(find.byKey(const ValueKey('analyze-menu')));
          await tester.pumpAndSettle();
          expect(service.pages!.first, 'assets/food/coffee.jpg');
          expect(find.text('V60 Ethiopia'), findsOneWidget);
          expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, false);
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('save-business-menu')),
                )
                .onPressed,
            isNull,
          );
          expect(find.text(l.scanMissingPrice), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('unconfigured AI keeps pages and manual entry; no fake dishes', (
    tester,
  ) async {
    final scanner = FakeScanService()..fail = true;
    final draft = MenuTestDraftStore();
    await mount(tester, scanner, draft);
    final l = AppLocalizations.of(
      tester.element(find.byType(MenuScannerScreen)),
    );
    await tester.tap(find.text(l.ui14));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('analyze-menu')));
    await tester.tap(find.byKey(const ValueKey('analyze-menu')));
    await tester.pumpAndSettle();
    expect(find.text(l.scanNotConfigured), findsOneWidget);
    expect(draft.draft!['pages'], hasLength(1));
    expect(find.text('V60 Ethiopia'), findsNothing);
    expect(find.text(l.ui2), findsOneWidget);
  });
  testWidgets('duplicate scan taps send once and preserve pending review', (
    tester,
  ) async {
    final scanner = FakeScanService()..pending = Completer();
    await mount(tester, scanner, MenuTestDraftStore());
    final l = AppLocalizations.of(
      tester.element(find.byType(MenuScannerScreen)),
    );
    await tester.tap(find.text(l.ui14));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('analyze-menu')));
    await tester.tap(find.byKey(const ValueKey('analyze-menu')));
    await tester.pump();
    expect(scanner.calls, 1);
    expect(find.byKey(const ValueKey('analyze-menu')), findsNothing);
    scanner.pending!.complete(const MenuScanResult([]));
    await tester.pumpAndSettle();
    expect(find.text(l.msNoItems), findsOneWidget);
  });
}
