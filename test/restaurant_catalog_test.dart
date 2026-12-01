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
        'name': number == 153 ? 'Harbor Café' : 'Listing $number',
        'nameAr': number == 153 ? 'مقهى الميناء' : '',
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

      final futureEvidence = RestaurantProfileData('cafe', {
        ...reviewed,
        'menuVerifiedAt': '2026-12-30',
        'research': {
          'researchedAt': '2026-12-30',
          'sources': [
            {'url': 'https://example.test/branch'},
          ],
        },
        'hoursEvidence': {
          'hours': '10:00–20:00',
          'sourceUrl': 'https://example.test/hours',
          'checkedAt': '2026-12-30',
        },
        'openingSchedule': {
          'timezone': 'Africa/Cairo',
          'week': {
            for (final day in ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'])
              day: [],
          },
          'address': 'Branch address',
          'sourceUrl': 'https://example.test/hours',
          'checkedAt': '2026-12-30',
        },
        'diningEvidence': {
          'address': 'Branch address',
          'options': ['dine_in'],
          'sourceUrl': 'https://example.test/dining',
          'checkedAt': '2026-12-30',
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
