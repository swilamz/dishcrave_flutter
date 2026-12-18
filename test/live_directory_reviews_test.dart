import 'package:dishcrave_flutter/restaurant_profile_repository.dart'
    as directory;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_menu.dart';
import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/menu_item_detail.dart';
import 'package:dishcrave_flutter/restaurant_picker.dart';
import 'package:dishcrave_flutter/restaurant_media_viewer.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';

Widget host(
  Widget child, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  locale: Locale(locale),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: dishcraveTheme(brightness),
  home: Scaffold(body: child),
);
void main() {
  for (final language in ['en', 'ar']) {
    testWidgets('Item review safe area and keyboard spacing $language', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final keyboard in [0.0, 240.0]) {
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.4),
                  padding: EdgeInsets.only(bottom: keyboard > 0 ? 0 : 34),
                  viewInsets: EdgeInsets.only(bottom: keyboard),
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: ItemReviewEditor(
                    restaurantId: 'test',
                    itemId: 'coffee',
                    send: (_, _) async {},
                  ),
                ),
              ),
            ),
            locale: language,
          ),
        );
        await tester.pumpAndSettle();
        final button = find.byType(FilledButton);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        final bottom = tester.getBottomLeft(button).dy;
        expect(568 - keyboard - bottom, closeTo(keyboard > 0 ? 12 : 34, 1));
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
  test('mixed menu provenance stays with the exact reviewed item', () {
    final row = directory.RestaurantProfileData.public('branch', {
      'menuItems': [
        {
          'id': 'pasta',
          'menuSourceUrl': 'https://example.org/current',
          'menuVerifiedAt': '2026-01-01',
          'menuScope': 'branch',
        },
        {'id': 'rice', 'menuSourceUrl': 'file:///secret'},
      ],
    });
    expect(row.menuSource, isNull);
    final item = row.menuProvenanceFor('pasta');
    expect(item.menuSource?.path, '/current');
    expect(item.menuScope, 'branch');
    expect(item.menuCheckedAt?.year, 2026);
    expect(row.menuProvenanceFor('rice').menuSource, isNull);
    expect(row.menuProvenanceFor('unknown').menuSource, isNull);
  });

  test('all researched menus use the existing strict structured model', () {
    final manifest = jsonDecode(
      File('data/alexandria_restaurants.json').readAsStringSync(),
    );
    for (final r in manifest['restaurants']) {
      final data = RestaurantProfileData(r['id'], Map<String, dynamic>.from(r));
      expect(restaurantItems(data).length, (r['menuItems'] as List).length);
      expect(data.verified, false);
      for (final item in r['menuItems']) {
        expect(BusinessMenuItem.parse(item), isNotNull);
      }
    }
  });
  test(
    'default customer feed contains no bundled demo posts or fictional tags',
    () async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      expect(store.posts, isEmpty);
      expect(placeFor(seedPosts.first), isNull);
      store.dispose();
    },
  );
  test('canonical item references survive draft/post serialization', () {
    final post = FoodPost(
      id: 'test',
      author: 'alice',
      media: 'assets/food/coffee.jpg',
      caption: 'Coffee',
      category: 'Coffee',
      businessRestaurantId: 'alex-costa-san-stefano',
      businessMenuItemId: 'flat-white',
    );
    final restored = FoodPost.fromJson(post.toJson());
    expect(restored.businessMenuItemId, 'flat-white');
    expect(restored.businessRestaurantId, post.businessRestaurantId);
  });
  test('post tags use the restaurant name without the directory branch', () {
    final branch = RestaurantProfileData('alex-pizza-minouche-san-stefano', {
      'name': 'Pizza Minouche · San Stefano',
      'branch': 'San Stefano Grand Plaza',
    });
    final independent = RestaurantProfileData('cafe', {
      'name': 'Coffee · Kitchen',
    });
    expect(branch.postTagName, 'Pizza Minouche');
    expect(branch.name, 'Pizza Minouche · San Stefano');
    expect(independent.postTagName, independent.name);
  });
  testWidgets('review removal names the review throughout confirmation', (
    tester,
  ) async {
    bool removed = false;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => ItemReviewEditor(
                restaurantId: 'test',
                itemId: 'coffee',
                initial: const {'rating': 4, 'text': 'Great', 'revision': 1},
                send: (_, remove) async {
                  removed = remove;
                },
              ),
            ),
            child: const Text('Open editor'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete review'));
    await tester.pumpAndSettle();
    expect(removed, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete review'));
    await tester.pumpAndSettle();
    expect(removed, isTrue);
    expect(find.text('Your review was deleted.'), findsOneWidget);
  });
  for (final locale in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      for (final width in [320.0, 430.0]) {
        testWidgets(
          'Create order and no duplicated restaurant dropdown $locale $brightness $width',
          (tester) async {
            SharedPreferences.setMockInitialValues({});
            tester.view.physicalSize = Size(width, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final store = SocialStore();
            await tester.pumpWidget(
              host(
                SocialScope(
                  store: store,
                  child: CreateScreen(onPublished: () {}),
                ),
                locale: locale,
                brightness: brightness,
              ),
            );
            await tester.pumpAndSettle();
            final tags = find.byWidgetPredicate(
              (w) =>
                  w is TextField &&
                  w.decoration?.labelText ==
                      (locale == 'ar' ? 'الوسوم' : 'Hashtags'),
            );
            await tester.scrollUntilVisible(
              tags,
              250,
              scrollable: find.byType(Scrollable).first,
            );
            expect(tags, findsOneWidget);
            expect(find.byType(DropdownButtonFormField<int>), findsNothing);
            final fields = find.byType(TextField);
            final labels = fields
                .evaluate()
                .map((e) => (e.widget as TextField).decoration?.labelText)
                .toList();
            expect(labels.last, locale == 'ar' ? 'الوسوم' : 'Hashtags');
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
            store.dispose();
          },
        );
      }
      testWidgets(
        'review failure retains text and selected rating $locale $brightness',
        (tester) async {
          await tester.pumpWidget(
            host(
              ItemReviewEditor(
                restaurantId: 'real-cafe',
                itemId: 'coffee',
                send: (_, _) async => throw StateError('offline'),
              ),
              locale: locale,
              brightness: brightness,
            ),
          );
          final l = AppLocalizations.of(
            tester.element(find.byType(ItemReviewEditor)),
          );
          await tester.tap(find.byType(FilledButton));
          await tester.pump();
          expect(find.text(l.itemRatingRequired), findsOneWidget);
          await tester.tap(find.byTooltip(l.guestRating(4)));
          await tester.pump();
          expect(find.text(l.itemRatingRequired), findsNothing);
          await tester.enterText(
            find.byType(TextField),
            'قهوة ممتازة / Great coffee',
          );
          await tester.tap(find.byType(FilledButton));
          await tester.pumpAndSettle();
          expect(find.text('قهوة ممتازة / Great coffee'), findsOneWidget);
          expect(
            tester
                .widgetList<IconButton>(find.byType(IconButton))
                .elementAt(3)
                .onPressed,
            isNotNull,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final locale in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'original listing cover fits long names at large text $locale $brightness',
        (tester) async {
          await tester.pumpWidget(
            host(
              MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: const Center(
                  child: SizedBox(
                    width: 276,
                    height: 128,
                    child: RestaurantCoverPlaceholder(
                      name: 'Restaurant with a long Alexandria branch name',
                      category: 'Coffee · Bakery · Dessert',
                    ),
                  ),
                ),
              ),
              locale: locale,
              brightness: brightness,
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'one live picker searches menu names and returns canonical identity',
    (tester) async {
      final r = RestaurantProfileData('alex-real', {
        'name': 'Real cafe',
        'address': 'Alexandria',
        'menuItems': [
          {
            'id': 'flat-white',
            'name': 'Flat White',
            'category': 'Coffee',
            'priceCents': null,
            'currency': 'EGP',
            'schemaVersion': 2,
          },
        ],
      });
      await tester.pumpWidget(
        host(RestaurantPicker(source: Stream.value([r]))),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Flat White');
      await tester.pump();
      expect(find.text('Real cafe'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.pumpWidget(host(MenuItemPicker(restaurant: r)));
      await tester.enterText(find.byType(TextField), 'unavailable');
      await tester.pump();
      expect(find.text('No menu items match your search.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('Flat White'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'flát white');
      await tester.pump();
      expect(find.text('Flat White'), findsOneWidget);
    },
  );
}
