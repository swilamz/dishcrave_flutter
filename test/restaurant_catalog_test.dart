import 'dart:async';

import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_catalog.dart';
import 'package:dishcrave_flutter/restaurant_picker.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

RestaurantCatalog catalogFixture(List<String?> reads) => RestaurantCatalog((
  cursor,
  limit,
) async {
  reads.add(cursor);
  final start = cursor == null ? 1 : int.parse(cursor) + 1;
  final rows = [
    for (var number = start; number < start + limit && number <= 200; number++)
      RestaurantProfileData(number.toString().padLeft(3, '0'), {
        'name': number == 153 || number == 193
            ? 'Harbor Café'
            : 'Listing $number',
        'nameAr': number == 153 ? 'مقهى الميناء' : '',
        if (number == 193) 'branch': 'East Harbor',
        'verificationStatus': 'unclaimed',
      }),
  ];
  return (
    rows: rows,
    cached: false,
    next: rows.length == limit ? rows.last.id : null,
  );
});

void main() {
  test(
    'catalog accepts only coherent customer summaries independent of dishes',
    () {
      RestaurantProfileData row(Object? summary) =>
          RestaurantProfileData.public('place', {
            'itemRatingAverage': 5,
            'customerRating': summary,
          });
      expect(row(null).customerRating, isNull);
      expect(
        row({
          'count': 0,
          'average': null,
          'distribution': [0, 0, 0, 0, 0],
        }).customerRating?.count,
        0,
      );
      for (final invalid in [
        [1, 2],
        [1, 0, 0, 0, 0],
        [0, 0, 2, 0, 0],
        [0, 0, -1, 4, -1],
      ]) {
        expect(
          row({'count': 2, 'average': 4, 'distribution': invalid})
              .customerRating,
          isNull,
        );
      }
      expect(
        row({
          'count': 2,
          'average': 4,
          'distribution': [0, 0, 1, 0, 1],
        }).customerRating?.average,
        4,
      );
    },
  );

  test('a pull keeps one refresh active across pages and leaves paging independent', () async {
    final reads = <String?>[];
    final catalog = catalogFixture(reads);
    addTearDown(catalog.dispose);
    await catalog.loadMore();
    reads.clear();
    final states = <bool>[];
    catalog.addListener(() {
      if (catalog.loading) states.add(catalog.refreshing);
    });
    await Future.wait([catalog.pullToRefresh(), catalog.pullToRefresh()]);
    expect(reads, [null, '032', '064']);
    expect(states, everyElement(isTrue));
    expect(catalog.refreshing, isFalse);
    await catalog.loadMore();
    expect(states.last, isFalse);
    expect(reads.last, '096');
  });

  test('search advances past the first page on one bounded cursor', () async {
    final reads = <String?>[];
    final catalog = catalogFixture(reads);
    addTearDown(catalog.dispose);
    await catalog.loadMore();
    final finished = Completer<void>();
    catalog.addListener(() {
      if (!catalog.loading && !finished.isCompleted) finished.complete();
    });

    catalog.setSearching(true);
    catalog.setSearching(true);
    await finished.future.timeout(const Duration(seconds: 2));

    expect(reads, [null, '032', '064', '096', '128']);
    expect(catalog.complete, isFalse);
    expect(
      catalog.rows!.singleWhere((row) => restaurantMatches(row, 'harobr')).id,
      '153',
    );
    catalog.setSearching(true);
    await Future<void>.delayed(Duration.zero);
    expect(reads, hasLength(5));
    await catalog.loadMore();
    expect(reads.last, '160');
  });

  test('clearing search stops queued reads after the current page', () async {
    final reads = <String?>[];
    final inFlight = Completer<RestaurantCatalogPage>();
    final catalog = RestaurantCatalog((cursor, _) {
      reads.add(cursor);
      return inFlight.future;
    });
    addTearDown(catalog.dispose);
    final finished = Completer<void>();
    catalog.addListener(() {
      if (!catalog.loading && !finished.isCompleted) finished.complete();
    });
    catalog.setSearching(true);
    catalog.setSearching(false);
    inFlight.complete((
      rows: <RestaurantProfileData>[],
      cached: false,
      next: '032',
    ));
    await finished.future.timeout(const Duration(seconds: 2));
    expect(reads, [null]);
    expect(catalog.complete, isFalse);
  });

  test('rapid search toggles cannot extend one automatic read burst', () async {
    final reads = <String?>[];
    final catalog = catalogFixture(reads);
    addTearDown(catalog.dispose);
    final finished = Completer<void>();
    void toggleDuringBurst() {
      if (!catalog.loading && !finished.isCompleted) {
        finished.complete();
      } else if (catalog.loading && catalog.rows != null) {
        catalog.setSearching(false);
        catalog.setSearching(true);
      }
    }

    catalog.addListener(toggleDuringBurst);
    catalog.setSearching(true);
    await finished.future.timeout(const Duration(seconds: 2));
    expect(reads, [null, '032', '064', '096']);
    expect(catalog.complete, isFalse);
    catalog.removeListener(toggleDuringBurst);
    await catalog.loadMore();
    expect(reads.last, '128');
  });

  test(
    'retry resumes the last confirmed cursor after a late cache or error',
    () async {
      final reads = <String?>[];
      final catalog = RestaurantCatalog((cursor, _) async {
        reads.add(cursor);
        final attempt = reads.length;
        if (attempt == 2) throw StateError('offline');
        return (
          rows: [
            RestaurantProfileData(attempt == 1 ? 'first' : 'second', {
              'name': 'Cafe',
            }),
          ],
          cached: attempt == 3,
          next: attempt == 1 ? 'first' : null,
        );
      });
      addTearDown(catalog.dispose);
      await catalog.loadMore(batches: 2);
      expect(catalog.failed, isTrue);
      expect(catalog.rows!.map((row) => row.id), ['first']);
      await catalog.refresh();
      expect(catalog.cached, isTrue);
      expect(catalog.complete, isFalse);
      expect(catalog.rows!.map((row) => row.id), ['first']);
      await catalog.refresh();
      expect(catalog.complete, isTrue);
      expect(catalog.cached, isFalse);
      expect(catalog.failed, isFalse);
      expect(catalog.rows!.map((row) => row.id), ['first', 'second']);
      expect(reads, [null, 'first', 'first', 'first']);
    },
  );

  test('cyclic cursor fails before merging its unconfirmed page', () async {
    final reads = <String?>[];
    final catalog = RestaurantCatalog((cursor, _) async {
      reads.add(cursor);
      final id = 'row${reads.length}';
      return (
        rows: [
          RestaurantProfileData(id, {'name': id}),
        ],
        cached: false,
        next: cursor == 'a' ? 'b' : 'a',
      );
    });
    addTearDown(catalog.dispose);
    await catalog.loadMore(batches: 4);
    expect(reads, [null, 'a', 'b']);
    expect(catalog.failed, isTrue);
    expect(catalog.complete, isFalse);
    expect(catalog.rows!.map((row) => row.id), ['row1', 'row2']);
  });

  testWidgets('Arabic picker finds a match beyond its first page', (
    tester,
  ) async {
    final reads = <String?>[];
    final catalog = catalogFixture(reads);
    addTearDown(catalog.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: RestaurantPicker(catalog: catalog)),
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, [null]);
    expect(find.text('مقهى الميناء'), findsNothing);
    await tester.enterText(find.byType(TextField), 'مَقْهَى الميناء');
    await tester.pump(const Duration(milliseconds: 221));
    await tester.pumpAndSettle();
    expect(find.text('مقهى الميناء'), findsOneWidget);
    expect(reads, [null, '032', '064', '096', '128']);
    expect(catalog.complete, isFalse);
    expect(
      find.text(
        AppLocalizations.of(tester.element(find.byType(Scaffold)))
            .placesSearchPartial,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'picker continues explicitly beyond automatic coverage and labels the branch',
    (tester) async {
      final reads = <String?>[];
      final catalog = catalogFixture(reads);
      addTearDown(catalog.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: RestaurantPicker(catalog: catalog)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Harbor East');
      // Local filtering is immediate; no stale first-page rows remain tappable.
      await tester.pump();
      expect(find.text('Listing 1'), findsNothing);
      await tester.pump(const Duration(milliseconds: 221));
      await tester.pumpAndSettle();
      expect(reads, [null, '032', '064', '096', '128']);
      expect(find.text('East Harbor'), findsNothing);
      final l = AppLocalizations.of(tester.element(find.byType(Scaffold)));
      expect(find.text(l.placesSearchPartial), findsOneWidget);
      await tester.tap(find.text(l.placesMore));
      await tester.pumpAndSettle();
      expect(catalog.complete, isTrue);
      expect(reads, [null, '032', '064', '096', '128', '160', '192']);
      expect(find.byKey(const ValueKey('193')), findsOneWidget);
      expect(find.text('East Harbor'), findsOneWidget);
      expect(find.text(l.placesSearchPartial), findsNothing);
    },
  );

  test(
    'catalog uses document boundaries and keeps partial coverage explicit',
    () async {
      final fixtures = [
        for (var i = 1; i <= 104; i++)
          RestaurantProfileData(i.toString().padLeft(3, '0'), {
            'name': i == 103 ? 'Harbor Café' : 'Listing $i',
            'verificationStatus': i < 35 ? 'draft' : 'unclaimed',
          }),
      ];
      final reads = <String?>[];
      final catalog = RestaurantCatalog((cursor, limit) async {
        reads.add(cursor);
        final rows = fixtures
            .where((r) => cursor == null || r.id.compareTo(cursor) > 0)
            .take(limit)
            .toList();
        return (
          rows: rows,
          cached: false,
          next: rows.length == limit ? rows.last.id : null,
        );
      });
      addTearDown(catalog.dispose);

      await catalog.loadMore(batches: 3);
      expect(reads, [null, '032', '064']);
      expect(catalog.rows!.first.id, '035');
      expect(catalog.complete, isFalse);
      expect(
        catalog.rows!.where((r) => restaurantMatches(r, 'harbor cafe')),
        isEmpty,
      );

      await catalog.loadMore();
      expect(catalog.complete, isTrue);
      expect(
        catalog.rows!
            .where((r) => restaurantMatches(r, 'harbor cafe'))
            .single
            .id,
        '103',
      );
      await catalog.loadMore();
      expect(reads, [null, '032', '064', '096']);
    },
  );

  test(
    'offline cache and errors preserve the same cursor for a retry',
    () async {
      final restaurant = RestaurantProfileData('cafe', {'name': 'Café'});
      final reads = <String?>[];
      final catalog = RestaurantCatalog((cursor, _) async {
        reads.add(cursor);
        if (reads.length == 2) throw StateError('offline');
        return (rows: [restaurant], cached: reads.length == 1, next: null);
      });
      addTearDown(catalog.dispose);
      await catalog.loadMore();
      expect(catalog.cached, isTrue);
      expect(catalog.complete, isFalse);
      expect(catalog.rows, [restaurant]);
      await catalog.loadMore();
      expect(catalog.failed, isTrue);
      expect(catalog.rows, [restaurant]);
      await catalog.loadMore();
      expect(catalog.failed, isFalse);
      expect(catalog.cached, isFalse);
      expect(catalog.complete, isTrue);
      expect(reads, [null, null, null]);
    },
  );

  test(
    'relevance covers Arabic, branches, accents, typos and published menu',
    () {
      final restaurant = RestaurantProfileData('cafe', {
        'name': 'Harbor Café',
        'nameAr': 'مقهى الميناء',
        'brand': 'Harbor Coffee',
        'branch': 'San Stefano',
        'city': 'الإسكندرية',
        'neighborhood': 'Corniche',
        'cuisine': 'Egyptian',
        'categories': ['Pastries'],
        'menuItems': [
          {'id': 'croissant', 'name': 'Almond croissant', 'priceCents': null},
          {
            'id': 'hidden',
            'name': 'Unpublished macchiato',
            'priceCents': null,
            'reviewStatus': 'pending',
          },
        ],
      });
      final incidental = RestaurantProfileData('other', {
        'name': 'Bistro',
        'address': 'Near Harbor Café',
        'followerCount': 90000,
      });
      for (final query in [
        'harbor cafe',
        'Harbor Coffee',
        'مَقْهَى الميناء',
        'اسكندريه',
        'harobr',
        'stefano corniche',
        'egyptian',
        'pastries',
        'croissant',
      ]) {
        expect(restaurantMatches(restaurant, query), isTrue, reason: query);
      }
      expect(restaurantMatches(restaurant, 'macchiato'), isFalse);
      expect(
        restaurantSearchScore(restaurant, 'harbor café')!,
        greaterThan(restaurantSearchScore(incidental, 'harbor café')!),
      );
    },
  );

  test(
    'normalization handles Arabic digits, hamza, formatting and Latin accents',
    () {
      expect(normalizeRestaurantSearch('شَارِع فُؤاد ١٢'), 'شارع فواد 12');
      expect(normalizeRestaurantSearch('شارع فواد ۱۲'), 'شارع فواد 12');
      expect(
        normalizeRestaurantSearch('Bruxie’s · De\u0301lices'),
        'bruxies delices',
      );
      expect(normalizeRestaurantSearch('مَـق\u200fهَى'), 'مقهي');
    },
  );

  test(
    'exact branch identity outranks incidental address and menu matches',
    () {
      final branch = RestaurantProfileData('san-stefano', {
        'name': 'Harbor Café',
        'nameAr': 'مقهى الميناء · سان ستيفانو',
        'brand': 'Harbor Café',
        'branch': 'San Stefano',
      });
      final other = RestaurantProfileData('raml', {
        'name': 'Harbor Café',
        'nameAr': 'مقهى الميناء · محطة الرمل',
        'brand': 'Harbor Café',
        'branch': 'Raml Station',
        'address': 'Near San Stefano',
        'addressAr': 'قرب سان ستيفانو',
      });
      for (final query in [
        'Harbor Cafe San Stefano',
        'Harbor سان ستيفانو',
        'سان ستيفانو',
      ]) {
        expect(
          restaurantSearchScore(branch, query)!,
          greaterThan(restaurantSearchScore(other, query)!),
          reason: query,
        );
      }
      expect(restaurantMatches(branch, 'Harbor Raml'), isFalse);
      expect(restaurantMatches(branch, 'or'), isFalse);
    },
  );

  test(
    'listing evidence is independent of ownership and bound to current details',
    () {
      final fields = <String, dynamic>{
        'name': 'Harbor Café',
        'verificationStatus': 'approved',
        'address': 'Branch address',
        'city': 'Alexandria',
        'latitude': 31.2,
        'longitude': 29.9,
        'hours': '10:00–20:00',
        'menuCoverage': 'partial',
        'menuVerifiedAt': '2026-11-17',
        'menuSourceUrl': 'https://example.test/menu',
        'research': {
          'researchedAt': '2026-11-17',
          'sources': [
            {'url': 'https://example.test/branch'},
          ],
        },
      };
      final ownership = RestaurantProfileData('cafe', fields);
      expect(ownership.verified, isTrue);
      expect(ownership.locationConfirmed, isFalse);
      expect(ownership.coordinates, isNull);
      expect(ownership.hoursConfirmed, isFalse);
      expect(ownership.listingCheckedAt, DateTime(2026, 11, 17));
      expect(ownership.menuCheckedAt, DateTime(2026, 11, 17));

      final reviewed = {
        ...fields,
        'locationEvidence': {
          'precision': 'branch',
          'address': 'Branch address',
          'latitude': 31.2,
          'longitude': 29.9,
          'sourceUrl': 'https://example.test/branch',
          'checkedAt': '2026-11-17',
          'sourceType': 'field_check',
          'confidence': 'high',
          'method': 'Confirmed against the branch entrance',
          'reviewer': 'Test reviewer',
        },
        'hoursEvidence': {
          'hours': '10:00–20:00',
          'sourceUrl': 'https://example.test/hours',
          'checkedAt': '2026-11-17',
        },
      };
      final confirmed = RestaurantProfileData('cafe', reviewed);
      expect(confirmed.locationConfirmed, isTrue);
      expect(confirmed.hoursConfirmed, isTrue);

      final tomorrow = DateTime.now()
          .toUtc()
          .add(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10);
      final futureEvidence = RestaurantProfileData('cafe', {
        ...reviewed,
        'menuVerifiedAt': tomorrow,
        'research': {
          'researchedAt': tomorrow,
          'sources': [
            {'url': 'https://example.test/branch'},
          ],
        },
        'hoursEvidence': {
          'hours': '10:00–20:00',
          'sourceUrl': 'https://example.test/hours',
          'checkedAt': tomorrow,
        },
        'openingSchedule': {
          'timezone': 'Africa/Cairo',
          'week': {
            for (final day in ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'])
              day: [],
          },
          'address': 'Branch address',
          'sourceUrl': 'https://example.test/hours',
          'checkedAt': tomorrow,
        },
        'diningEvidence': {
          'address': 'Branch address',
          'options': ['dine_in'],
          'sourceUrl': 'https://example.test/dining',
          'checkedAt': tomorrow,
        },
      });
      expect(futureEvidence.menuCheckedAt, isNull);
      expect(futureEvidence.listingCheckedAt, isNull);
      expect(futureEvidence.hoursConfirmed, isFalse);
      expect(futureEvidence.openingSchedule, isNull);
      expect(futureEvidence.verifiedOptions('diningEvidence'), isEmpty);

      final updated = RestaurantProfileData('cafe', {
        ...reviewed,
        'address': 'Changed address',
        'hours': '11:00–21:00',
        'menuUpdatedAt': DateTime(2026, 11, 18),
      });
      expect(updated.locationConfirmed, isFalse);
      expect(updated.coordinates, isNull);
      expect(updated.hoursConfirmed, isFalse);
      expect(updated.menuCheckedAt, isNull);
      expect(updated.menuSource, isNull);
    },
  );
}
