import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_menu.dart';
import 'package:dishcrave_flutter/dish_plate_icon.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/menu_scanner.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/menu_fakes.dart';

Future<void> _mount(
  WidgetTester tester,
  MenuMemoryRepository repo, {
  String language = 'en',
  Brightness brightness = Brightness.light,
  String uid = 'owner',
  String role = 'business',
  bool manage = false,
  MenuTestRecognizer? recognizer,
}) async {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = SocialStore()
    ..profileUserId = uid
    ..accountKind = role;
  addTearDown(store.dispose);
  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(language),
        theme: dishcraveTheme(brightness),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MenuScannerScreen(
                    restaurantId: 'restaurant',
                    manage: manage,
                    repository: repo,
                    drafts: MenuTestDraftStore(),
                    recognizer: recognizer ?? MenuTestRecognizer([]),
                    pickImage: (_) async => 'assets/food/pasta.jpg',
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  for (final brightness in Brightness.values) {
    for (final language in ['en', 'ar']) {
      testWidgets(
        'fork and plate default empty glyph; scanner retains sparkles $brightness $language',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: dishcraveTheme(brightness),
              home: const Scaffold(
                body: EmptyState('Food', 'Discover something'),
              ),
            ),
          );
          expect(find.byType(DishPlateIcon), findsOneWidget);
          expect(find.byIcon(Icons.auto_awesome_outlined), findsNothing);
          final repo = MenuMemoryRepository();
          await _mount(
            tester,
            repo,
            language: language,
            brightness: brightness,
          );
          expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'only real restaurant managers can scan, even for a business account',
    (tester) async {
      await _mount(tester, MenuMemoryRepository(manager: 'another-owner'));
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byIcon(Icons.auto_awesome), findsNothing);
      expect(find.text('Take a photo'), findsNothing);
    },
  );
  testWidgets('an approved manager can scan from a reviewer login', (
    tester,
  ) async {
    await _mount(tester, MenuMemoryRepository(), role: 'reviewer');
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
  });
  testWidgets('pending verification cannot unlock the scanner', (tester) async {
    await _mount(tester, MenuMemoryRepository(status: 'pending'));
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
  });
  testWidgets(
    'manual item validates EGP price, uses stable restaurant identity and persists on save',
    (tester) async {
      final repo = MenuMemoryRepository();
      await _mount(tester, repo);
      final l = AppLocalizations.of(
        tester.element(find.byType(MenuScannerScreen)),
      );
      await tester.tap(find.text(l.ui2));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('menu-item-name')),
        'Flat white',
      );
      await tester.enterText(
        find.byKey(const ValueKey('menu-item-price')),
        'wrong',
      );
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(find.text(l.scanPriceInvalid), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('menu-item-price')),
        '١٢٠٫٥٠',
      );
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(find.text('Flat white'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('save-business-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(repo.savedId, 'restaurant');
      expect(repo.savedUid, 'owner');
      expect(repo.savedItems!.single.priceCents, 12050);
      expect(find.text('Open'), findsOneWidget);
    },
  );
  testWidgets(
    'real recognized candidates preserve existing dishes and failed saves retain the draft',
    (tester) async {
      const original = BusinessMenuItem(
        id: 'old',
        name: 'Tea',
        priceCents: 4000,
      );
      const detected = BusinessMenuItem(
        id: 'recognized',
        name: 'Coffee',
        priceCents: 6500,
      );
      final repo = MenuMemoryRepository(items: [original]);
      await _mount(tester, repo, recognizer: MenuTestRecognizer([detected]));
      final l = AppLocalizations.of(
        tester.element(find.byType(MenuScannerScreen)),
      );
      await tester.tap(find.text(l.ui14));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('analyze-menu')));
      await tester.tap(find.byKey(const ValueKey('analyze-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Tea'), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
      repo.fail = true;
      await tester.tap(find.byKey(const ValueKey('save-business-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(find.text(l.msSaveFailed), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);
      final request = repo.lastRequestId;
      repo.fail = false;
      repo.pending = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('save-business-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.bizSave));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save-business-menu')));
      expect(repo.saves, 2);
      repo.pending!.complete();
      await tester.pumpAndSettle();
      expect(repo.lastRequestId, request);
      expect(repo.savedItems!.map((v) => v.name), ['Tea', 'Coffee']);
    },
  );
  testWidgets('recognition failure never inserts fake dishes', (tester) async {
    final recognizer = MenuTestRecognizer([])..fail = true;
    await _mount(tester, MenuMemoryRepository(), recognizer: recognizer);
    final l = AppLocalizations.of(
      tester.element(find.byType(MenuScannerScreen)),
    );
    await tester.tap(find.text(l.ui14));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('analyze-menu')));
    await tester.tap(find.byKey(const ValueKey('analyze-menu')));
    await tester.pumpAndSettle();
    expect(find.text(l.scanServiceFailed), findsOneWidget);
    expect(find.text('Grilled Chicken Plate'), findsNothing);
    expect(find.text(l.ui2), findsOneWidget);
  });
}
