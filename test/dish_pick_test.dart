import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/dish_pick.dart';
import 'package:dishcrave_flutter/dish_pick_engine.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Db extends Fake implements FirebaseFirestore {}

Map<String, dynamic> menu() => {
  'restaurants': [
    for (var i = 0; i < 6; i++)
      <String, dynamic>{
        'id': 'r$i',
        'name': 'Cafe $i',
        'branch': 'Station $i',
        'verificationStatus': 'approved',
        'menuItems': [
          <String, dynamic>{
            'id': 'd$i',
            'name': 'Latte $i',
            'category': 'Coffee',
            'priceCents': i == 0 ? null : 9000 + i * 500,
            'currency': 'EGP',
            'saved': false,
            'score': i == 3 ? 30 : 0,
          },
        ],
      },
  ],
};
void main() {
  test('sweet Arabic keywords match whole words without matching halloumi', () {
    final dish = PickDish.decode(menu()).first;
    dish.item['category'] = '';
    for (final name in [
      'حلومي',
      'جبنة حلومي',
      'الحلومي',
      'حلو',
      'حلويات',
      'حلوى',
      'الحلو',
      'طبق الحلويات، صغير',
      'حَلْوَى',
    ]) {
      dish.item['name'] = name;
      expect(
        dish.matches(Craving.sweet),
        !name.contains('حلومي'),
        reason: name,
      );
    }
  });
  test('ful is a street food token, not an English suffix', () {
    final dish = PickDish.decode(menu()).first;
    dish.item['category'] = '';
    for (final name in ['beautiful', 'colourful', 'ful medames', 'Hot FUL!']) {
      dish.item['name'] = name;
      expect(dish.matches(Craving.street), name.contains(' '), reason: name);
    }
  });

  test('budget excludes missing prices and observes exact boundaries, branch and hours', () {
    final dishes = PickDish.decode(menu());
    final f = PickFilters()..budget = 0;
    List<String> ids() =>
        pickDishes(dishes, f, now: DateTime(2026)).map((d) => d.id).toList();
    expect(ids(), ['d1']);
    f.budget = 1;
    f.area = 'Station 2';
    expect(ids(), ['d2']);
    f.open = true;
    expect(ids(), isEmpty);
    f.open = false;
    f.diet = 'vegan';
    expect(ids(), isEmpty);
    f.diet = null;
    f.cravings.add(Craving.pizza);
    expect(ids(), isEmpty);
    f.cravings.add(Craving.coffee);
    expect(ids(), ['d2']);
    dishes[2].item['disliked'] = true;
    expect(ids(), isEmpty);
  });
  test(
    'prefers taste matches, deduplicates and rotates between restaurants',
    () {
      final dishes = PickDish.decode(menu());
      final f = PickFilters();
      final first = pickDishes([...dishes, ...dishes], f, now: DateTime(2026));
      expect(first.first.id, 'd3');
      final seen = first.map((d) => d.key).toSet();
      expect(seen, hasLength(3));
      final second = pickDishes(
        dishes,
        f,
        now: DateTime(2026),
        previous: seen,
        rotation: 1,
      );
      expect(second.any((d) => seen.contains(d.key)), false);
    },
  );
  for (final lang in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'DishPick $lang $brightness quick pick, bookmark and filters',
        (t) async {
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = const Size(320, 700);
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          final simulateOffline =
              lang == 'ar' && brightness == Brightness.light;
          final failSecondPage = lang == 'en' && brightness == Brightness.dark;
          int loads = 0;
          final client = LocalMediaClient(
            baseUrl: 'https://media.example.test',
            userId: () => 'viewer',
            token: () async => 'test',
            client: MockClient((req) async {
              expect(req.headers['authorization'], 'Bearer test');
              if (req.method == 'PUT') {
                expect(req.url.path, '/v1/dish-pick/saved');
                return http.Response(
                  jsonEncode({'saved': jsonDecode(req.body)['saved']}),
                  200,
                );
              }
              loads++;
              if ((simulateOffline && loads == 1) ||
                  (failSecondPage && loads == 2)) {
                return http.Response('{}', 503);
              }
              final page = menu();
              final rows = page['restaurants'] as List;
              if (req.url.queryParameters['after'] == null) {
                page['restaurants'] = rows.take(3).toList();
                page['next'] = 'r2';
              } else {
                expect(req.url.queryParameters['after'], 'r2');
                page['restaurants'] = rows.skip(3).toList();
              }
              return http.Response(jsonEncode(page), 200);
            }),
          );
          final store = SocialStore(
            remotePosts: FirestorePosts(firestore: _Db(), media: client),
          )..profileUserId = 'viewer';
          addTearDown(store.dispose);
          await t.pumpWidget(
            SocialScope(
              store: store,
              child: MaterialApp(
                theme: dishcraveTheme(brightness),
                locale: Locale(lang),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(
                      brightness == Brightness.dark ? 1.5 : 1,
                    ),
                  ),
                  child: child!,
                ),
                home: Scaffold(
                  body: ListView(children: const [DishPickEntry()]),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          final l = AppLocalizations.of(t.element(find.byType(DishPickEntry)));
          Future<void> tap(Finder f) async {
            if (f.evaluate().isEmpty) {
              await t.scrollUntilVisible(
                f,
                240,
                scrollable: find.byType(Scrollable).first,
              );
            }
            await t.ensureVisible(f);
            await t.pumpAndSettle();
            await t.tap(f);
            await t.pumpAndSettle();
          }

          await tap(find.text(l.pickTitle));
          await tap(find.text(l.pickQuick));
          if (simulateOffline || failSecondPage) {
            expect(find.text(l.pickError), findsOneWidget);
            await tap(find.text(l.retry));
          }
          expect(find.text('Latte 3'), findsOneWidget);
          await tap(find.byTooltip(l.pickSave).first);
          await tap(find.byTooltip(l.pickSaved));
          await tap(find.byTooltip(l.pickRemove));
          expect(find.text(l.pickEmptySaved), findsOneWidget);
          await t.tap(find.byType(BackButton));
          await t.pumpAndSettle();
          await tap(find.text(l.pickMore));
          expect(find.text('Latte 3'), findsNothing);
          await t.tap(find.byType(BackButton));
          await t.pumpAndSettle();
          await tap(find.text(l.pickUnder));
          await tap(find.text(l.pickFilters));
          await tap(find.text(l.pickFind));
          expect(find.text('Latte 1'), findsOneWidget);
          expect(loads, simulateOffline || failSecondPage ? 3 : 2);
        },
      );
    }
  }
}
