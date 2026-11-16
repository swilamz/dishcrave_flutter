import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_menu.dart';
import 'package:dishcrave_flutter/business_menu_widgets.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _coffee = BusinessMenuItem(
  id: 'coffee-id',
  name: 'V60 Ethiopia Yirgacheffe',
  originalName: 'في ٦٠ إثيوبيا',
  priceCents: null,
  currency: 'EGP',
  category: 'Manual Brewing',
  description: 'Only the description printed on the source.',
  variants: [
    MenuOption(name: 'Hot', priceCents: 18000),
    MenuOption(name: 'Iced', priceCents: null),
  ],
  modifiers: [
    MenuOption(name: 'Oat milk', priceCents: 3500, appliesTo: 'Latte only'),
  ],
  sourcePage: 2,
  sourceMediaId: 'source-private',
  sourceText: 'PRIVATE SOURCE EXTRACT',
  warnings: ['missing_price'],
  reviewStatus: 'pending',
);

Widget _app(
  Widget child, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  locale: Locale(language),
  theme: dishcraveTheme(brightness),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  test('v2 coffee round trip preserves variants, add-ons, null prices, currency and evidence', () {
    final decoded = BusinessMenuItem.parse(_coffee.toJson())!;
    expect(decoded.toJson(), _coffee.toJson());
    expect(decoded.priceCents, isNull);
    expect(decoded.variants[1].priceCents, isNull);
    expect(decoded.modifiers.single.priceCents, 3500);
    expect(decoded.modifiers.single.appliesTo, 'Latte only');
    expect(decoded.sourceText, 'PRIVATE SOURCE EXTRACT');
    expect(decoded.sourceMediaId, 'source-private');
    expect(decoded.copyWith(priceCents: 0).priceCents, 0);
    expect(
      decoded.copyWith(priceCents: null, description: null).description,
      isNull,
    );
  });
  test('legacy simple menus remain readable without fabricated variation information', () {
    final decoded = BusinessMenuItem.parse({
      'id': 'legacy',
      'name': 'Tea',
      'priceCents': 4000,
      'currency': 'EGP',
      'category': 'Tea',
    })!;
    expect(decoded.name, 'Tea');
    expect(decoded.priceCents, 4000);
    expect(decoded.variants, isEmpty);
    expect(decoded.modifiers, isEmpty);
    expect(decoded.reviewStatus, 'approved');
    expect(decoded.sourceText, isNull);
  });
  test('invalid structured output is rejected instead of silently dropping prices or options', () {
    final base = _coffee.toJson();
    for (final invalid in [
      {...base, 'priceCents': -1},
      {...base, 'priceCents': 2.5},
      {...base, 'currency': 'not-currency'},
      {...base, 'sourcePage': 0},
      {
        ...base,
        'variants': [
          {'name': 'Large', 'priceCents': 'wrong'},
        ],
      },
      {...base, 'modifiers': 'not a list'},
      {
        ...base,
        'warnings': [42],
      },
    ]) {
      expect(BusinessMenuItem.parse(invalid), isNull);
    }
    expect(
      BusinessMenuItem.parse({...base, 'currency': null})!.currency,
      isNull,
    );
  });
  test('Arabic/Persian price edits retain exact minor units and distinguish missing and free', () {
    expect(parseMenuPrice('١٢٠٫٥٠'), 12050);
    expect(parseMenuPrice('۱۲۳٫۴۵'), 12345);
    expect(parseMenuPrice('0'), 0);
    expect(parseMenuPrice(''), isNull);
    expect(parseMenuPrice('1.005'), isNull);
    expect(parseMenuPrice('1000000.01'), isNull);
    expect(parseMenuPrice('120 EGP'), isNull);
  });
  for (final brightness in Brightness.values) {
    for (final language in ['en', 'ar']) {
      testWidgets(
        'public coffee menu is readable, source evidence private $brightness $language',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            _app(
              const SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: BusinessMenuRow(_coffee),
                ),
              ),
              language: language,
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(BusinessMenuRow)),
          );
          expect(find.text('V60 Ethiopia Yirgacheffe'), findsOneWidget);
          expect(find.text('في ٦٠ إثيوبيا'), findsOneWidget);
          expect(find.text(l.scanPriceNotListed), findsNWidgets(2));
          expect(find.text('Hot'), findsOneWidget);
          expect(find.text('Iced'), findsOneWidget);
          expect(find.text(l.scanVariants), findsOneWidget);
          expect(find.text(l.scanAddOns), findsOneWidget);
          expect(find.text('Latte only'), findsOneWidget);
          expect(find.text('PRIVATE SOURCE EXTRACT'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'owner can correct coffee variant and add-on prices without losing source evidence',
    (tester) async {
      BusinessMenuItem? saved;
      late AppLocalizations l;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) {
              l = AppLocalizations.of(context);
              return TextButton(
                onPressed: () async {
                  saved = await editBusinessMenuItem(context, item: _coffee);
                },
                child: const Text('Edit'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('variant-price-1')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('variant-price-1')),
        '١٩٥٫٥٠',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('modifier-price-0')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('modifier-price-0')),
        '٤٠',
      );
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.priceCents, isNull);
      expect(saved!.variants[1].priceCents, 19550);
      expect(saved!.modifiers.single.priceCents, 4000);
      expect(saved!.reviewStatus, 'approved');
      expect(saved!.sourceMediaId, _coffee.sourceMediaId);
      expect(saved!.sourceText, _coffee.sourceText);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'review form supports adding/removing options on narrow Arabic dark screen with keyboard inset',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => editBusinessMenuItem(context, item: _coffee),
              child: const Text('Edit'),
            ),
          ),
          language: 'ar',
          brightness: Brightness.dark,
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('add-menu-variant')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('add-menu-variant')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('variant-name-2')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('variant-name-2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('variant-name-2')),
        'Double',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('variant-price-2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('variant-price-2')),
        '85',
      );
      final l = AppLocalizations.of(tester.element(find.byType(AlertDialog)));
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final remove = find.byTooltip(l.scanRemoveOption).at(2);
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('variant-name-2')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(l.cancel));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
