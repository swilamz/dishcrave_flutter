import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dishcrave_flutter/restaurant_picker.dart' show restaurantItems;

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_catalog.dart';
import 'package:dishcrave_flutter/restaurant_coordinates.dart';
import 'package:dishcrave_flutter/restaurant_discovery_filters.dart';
import 'package:dishcrave_flutter/restaurant_filters_sheet.dart';
import 'package:dishcrave_flutter/restaurant_map.dart';
import 'package:dishcrave_flutter/restaurant_map_data.dart';
import 'package:dishcrave_flutter/restaurant_map_surface.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

RestaurantProfileData listing(
  String id,
  String name,
  double? lat,
  double? lon, {
  Map<String, Object?> extra = const {},
}) => RestaurantProfileData(id, {
  'name': name,
  'city': 'Alexandria',
  'address': 'Test Street, Alexandria, Egypt',
  'verificationStatus': 'unclaimed',
  'category': 'Coffee',
  'latitude': lat,
  'longitude': lon,
  if (lat != null && lon != null)
    'locationEvidence': {
      'precision': 'branch',
      'address': 'Test Street, Alexandria, Egypt',
      'latitude': lat,
      'longitude': lon,
      'sourceUrl': 'https://example.test/branches/$id',
      'checkedAt': '2026-11-17',
      'sourceType': 'field_check',
      'confidence': 'high',
      'method': 'Confirmed against the branch entrance',
      'reviewer': 'Test reviewer',
    },
  ...extra,
});

final coffee = listing(
  'coffee',
  'Synthetic café',
  31.21,
  29.94,
  extra: {
    'customerRating': {
      'count': 2,
      'average': 4,
      'distribution': [0, 0, 1, 0, 1],
    },
    'nameAr': 'المقهى التجريبي',
    'branch': 'East Branch',
  },
);
final pizza = listing(
  'pizza',
  'Synthetic pizzeria',
  31.24,
  29.98,
  extra: {
    'category': 'Pizza',
    'googlePlaceId': 'test_place_id',
    'placeIdEvidence': {
      'precision': 'branch',
      'address': 'Test Street, Alexandria, Egypt',
      'placeId': 'test_place_id',
      'sourceUrl': 'https://example.test/branch',
      'checkedAt': '2026-11-17',
      'sourceType': 'official_locator',
      'confidence': 'high',
      'method': 'Matched the official branch locator',
      'reviewer': 'Test reviewer',
    },
  },
);
final addressOnly = listing('address', 'Address only', null, null);
RestaurantMapSnapshot catalog(
  List<RestaurantProfileData> rows, {
  bool cached = false,
}) => (restaurants: rows, fromCache: cached);

class _Tiles extends TileProvider {
  final ImageProvider image = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP48OHDfwAJdAPQXHvArAAAAABJRU5ErkJggg==',
    ),
  );
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      image;
}

class _RetryTiles extends _Tiles {
  bool offline = true;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      offline
      ? const AssetImage('assets/missing-test-tile.png')
      : super.getImage(coordinates, options);
}

Widget _app(
  Widget child, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  theme: dishcraveTheme(brightness),
  locale: Locale(language),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Finder _pin(String id) => find.byKey(ValueKey('restaurant-map-pin-$id'));
MapController _camera(WidgetTester tester) =>
    tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;

void main() {
  test('Alexandria expansion keeps partial menus and only evidence-backed pins and schedules', () {
    final manifest = jsonDecode(
      File('data/alexandria_expansion.json').readAsStringSync(),
    ) as Map;
    final listings = <RestaurantProfileData>[];
    for (final row
        in (manifest['restaurants'] as List).cast<Map<String, dynamic>>()) {
      final evidence = row['locationEvidence'] as Map?;
      final listing = RestaurantProfileData.public(row['id'], {
        ...row,
        'location': row['address'],
        'verificationStatus': 'unclaimed',
        if (evidence != null) ...{
          'locationEvidence': Map.of(evidence)
            ..remove('reviewer')
            ..remove('method'),
          'locationEvidenceVerified': true,
        },
      });
      listings.add(listing);
      expect(
        restaurantItems(listing).map((item) => item.id),
        (row['menuItems'] as List).map((item) => item['id']),
        reason: listing.id,
      );
      expect(
        listing.openingSchedule != null,
        row['openingSchedule'] != null,
        reason: listing.id,
      );
      expect(listing.coordinates != null, evidence != null, reason: listing.id);
      if (evidence != null) {
        expect(
          listing.directionsUri.toString(),
          contains(row['latitude'].toString()),
        );
        expect(
          listing.directionsUri.toString(),
          contains(row['longitude'].toString()),
        );
      }
    }
    final map = filterRestaurantMap(listings, '', 'All');
    expect(map.matches, listings.length);
    expect(
      map.pins.expand((pin) => pin.restaurants).map((r) => r.id),
      unorderedEquals(
        listings.where((r) => r.coordinates != null).map((r) => r.id),
      ),
    );
    expect(
      filterRestaurantMap(
        listings,
        'مشمش',
        'All',
      ).pins.single.restaurants.single.id,
      'alex-mshmsh-shads',
    );
  });
  test('coordinate validation rejects absent, malformed, placeholder, swapped and approximate pairs', () {
    expect(RestaurantCoordinates.parse('31.2', 29.9), isNull);
    expect(RestaurantCoordinates.parse(double.nan, 29.9), isNull);
    expect(RestaurantCoordinates.parse(31, 181), isNull);
    expect(RestaurantCoordinates.parse(90, 12), isNull);
    expect(RestaurantCoordinates.parse(0, 0), isNull);
    expect(listing('swapped', 'Reversed', 29.94, 31.21).coordinates, isNull);
    expect(
      listing(
        'legacy',
        'Unreviewed coordinates',
        31.21,
        29.94,
        extra: {'locationEvidence': null},
      ).coordinates,
      isNull,
    );
    expect(
      listing(
        'incomplete',
        'Incomplete evidence',
        31.21,
        29.94,
        extra: {
          'locationEvidence': {
            'precision': 'branch',
            'address': 'Test Street, Alexandria, Egypt',
            'latitude': 31.21,
            'longitude': 29.94,
            'checkedAt': '2026-11-17',
            'sourceType': 'field_check',
            'method': 'Confirmed against the branch entrance',
            'reviewer': 'Test reviewer',
          },
        },
      ).coordinates,
      isNull,
    );
    expect(
      listing(
        'approximate',
        'Approximate',
        31.21,
        29.94,
        extra: {
          'locationEvidence': {'precision': 'neighborhood'},
        },
      ).coordinates,
      isNull,
    );
    expect(coffee.coordinates?.latitude, 31.21);
  });

  test('map filters canonical data and groups coincident branches without dropping either branch', () {
    final near = listing('near', 'Nearby café', 31.21006, 29.94003);
    final blocked = listing(
      'blocked',
      'Suspended café',
      31.24,
      29.95,
      extra: {'suspended': true},
    );
    final deleted = listing(
      'deleted',
      'Deleted café',
      31.24,
      29.95,
      extra: {'deleted': true},
    );
    final data = [coffee, near, blocked, deleted, pizza, addressOnly, coffee];
    final all = filterRestaurantMap(data, '', 'All');
    expect(all.matches, 4);
    expect(all.pins.map((p) => p.restaurants.map((r) => r.id)), [
      ['coffee', 'near'],
      ['pizza'],
    ]);
    expect(
      filterRestaurantMap(
        data,
        'المقهى',
        'Coffee',
      ).pins.single.restaurants.single.id,
      'coffee',
    );
    expect(
      filterRestaurantMap(
        data,
        'East Branch',
        'Coffee',
      ).pins.single.restaurants.single.id,
      'coffee',
    );
    expect(filterRestaurantMap(data, 'East Branch', 'Pizza').matches, 0);
    expect(filterRestaurantMap(data, 'Address only', 'All').matches, 1);
    expect(filterRestaurantMap(data, 'Address only', 'All').pins, isEmpty);
  });

  test('directions prefer a known place ID, then coordinates, then encoded address', () {
    expect(
      pizza.directionsUri?.queryParameters['destination_place_id'],
      'test_place_id',
    );
    expect(coffee.directionsUri?.queryParameters['destination'], '31.21,29.94');
    expect(
      addressOnly.directionsUri?.queryParameters['destination'],
      'Address only, Test Street, Alexandria, Egypt',
    );
    expect(
      RestaurantProfileData('unknown', {'name': 'Unknown'}).directionsUri,
      isNull,
    );
  });

  testWidgets('Explore responds immediately to category labels and clear', (
    tester,
  ) async {
    final store = SocialStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      SocialScope(store: store, child: _app(const ExploreScreen())),
    );
    final burger = find.text('Burgers').first;
    final theme = Theme.of(tester.element(burger));
    expect(theme.highlightColor, Colors.transparent);
    expect(theme.splashColor, Colors.transparent);
    final places = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, 'Places'),
    );
    expect(places.backgroundColor, Colors.transparent);
    await tester.tap(burger);
    await tester.pump();
    expect(
      tester
          .getSemantics(find.text('Burgers').first)
          .flagsCollection
          .isSelected
          .name,
      'isTrue',
    );
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'pizza');
    await tester.pump();
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.byTooltip('Clear search'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  for (final language in ['en', 'ar']) {
    testWidgets('Filters stay actionable on short screens in $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final catalog = RestaurantCatalog(
        (_, _) async => (rows: [pizza], cached: false, next: null),
      );
      addTearDown(catalog.dispose);
      await catalog.refresh();
      RestaurantFilters filters = (
        city: 'Alexandria',
        cuisine: 'Pizza',
        neighborhood: null,
        availability: null,
        dietary: null,
        dining: null,
        openNow: true,
        itemBudget: 10000,
      );
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, update) => RestaurantFilterButton(
              catalog: catalog,
              filters: filters,
              onChanged: (value) => update(() => filters = value),
            ),
          ),
          language: language,
          brightness: language == 'ar' ? Brightness.dark : Brightness.light,
        ),
      );
      final context = tester.element(find.byType(RestaurantFilterButton));
      final l = AppLocalizations.of(context);
      final count = MaterialLocalizations.of(context).formatDecimal(4);
      await tester.tap(find.text('${l.discoveryFilters} ($count)'));
      await tester.pumpAndSettle();
      final apply = find.text(l.discoveryApplyFilters);
      final position = tester.getCenter(apply);
      await tester.drag(find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(tester.getCenter(apply), position);
      await tester.tap(apply);
      await tester.pumpAndSettle();
      expect(filters.city, 'Alexandria');
      await tester.tap(find.text(l.discoveryClearFilters));
      await tester.pumpAndSettle();
      expect(filters, noRestaurantFilters);
      expect(find.text(l.discoveryFilters), findsOneWidget);
    });
  }

  testWidgets(
    'Explore Map mounts a real viewport lazily and reuses its stream and camera after Places',
    (tester) async {
      final store = SocialStore();
      addTearDown(store.dispose);
      int subscriptions = 0;
      Stream<RestaurantMapSnapshot> source() {
        subscriptions++;
        return Stream.value(catalog([addressOnly]));
      }

      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: _app(ExploreScreen(mapSource: source)),
        ),
      );
      expect(subscriptions, 0);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Map'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Map'));
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(
        find.text('Restaurant pins will appear as locations are verified.'),
        findsOneWidget,
      );
      expect(find.text(addressOnly.name), findsNothing);
      expect(subscriptions, 1);
      final camera = _camera(tester);
      expect(camera.camera.center, const LatLng(31.2089, 29.9553));
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pump();
      expect(camera.camera.zoom, 13);
      final browse = find.text('Browse restaurants');
      await tester.ensureVisible(browse);
      await tester.tap(browse);
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsNothing);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Map'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Map'));
      await tester.pumpAndSettle();
      expect(_camera(tester), same(camera));
      expect(camera.camera.zoom, 13);
      expect(subscriptions, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'marker taps, filters, canonical profile and directions work independently of camera updates',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final snapshots = StreamController<RestaurantMapSnapshot>();
      final filter = ValueNotifier(('', 'All'));
      final tiles = _Tiles();
      Stream<RestaurantMapSnapshot> source() => snapshots.stream;
      final opened = <String>[];
      var browseRequests = 0;
      Uri? destination;
      addTearDown(snapshots.close);
      addTearDown(filter.dispose);
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            child: ValueListenableBuilder(
              valueListenable: filter,
              builder: (context, value, _) => RestaurantMap(
                query: value.$1,
                category: value.$2,
                source: source,
                tileProvider: tiles,
                onBrowse: () => browseRequests++,
                openProfile: opened.add,
                openDirections: (uri) async {
                  destination = uri;
                  return true;
                },
              ),
            ),
          ),
        ),
      );
      snapshots.add(catalog([coffee, pizza]));
      await tester.pumpAndSettle();
      final camera = _camera(tester);
      expect(
        camera.camera.visibleBounds.contains(const LatLng(31.21, 29.94)),
        isTrue,
      );
      expect(
        camera.camera.visibleBounds.contains(const LatLng(31.24, 29.98)),
        isTrue,
      );
      final center = camera.camera.center;
      expect(_pin('coffee'), findsOneWidget);
      expect(_pin('pizza'), findsOneWidget);
      await tester.tap(_pin('coffee'));
      await tester.pumpAndSettle();
      expect(find.text(coffee.name), findsOneWidget);
      expect(find.text('2 customer ratings'), findsOneWidget);
      await tester.tap(_pin('pizza'));
      await tester.pumpAndSettle();
      expect(find.text(coffee.name), findsNothing);
      expect(find.text(pizza.name), findsOneWidget);
      await tester.tap(find.text('View restaurant'));
      expect(opened, ['pizza']);
      await tester.tap(find.text('Directions'));
      await tester.pumpAndSettle();
      expect(
        destination?.queryParameters['destination_place_id'],
        'test_place_id',
      );
      filter.value = ('المقهى', 'Coffee');
      await tester.pumpAndSettle();
      expect(_pin('pizza'), findsNothing);
      expect(_pin('coffee'), findsOneWidget);
      expect(find.text(pizza.name), findsNothing);
      expect(camera.camera.center, center);
      filter.value = ('', 'All');
      await tester.pumpAndSettle();
      expect(_pin('pizza'), findsOneWidget);
      expect(find.text(pizza.name), findsNothing);
      final sharedPin = listing('shared', 'Synthetic branch', 31.21, 29.94);
      snapshots.add(catalog([coffee, sharedPin, pizza, addressOnly]));
      await tester.pumpAndSettle();
      expect(camera.camera.center, center);
      expect(_pin('address'), findsNothing);
      expect(find.text('1 match has no verified pin.'), findsOneWidget);
      final browse = find.text('Browse restaurants');
      await tester.ensureVisible(browse);
      await tester.tap(browse);
      expect(browseRequests, 1);
      filter.value = ('Synthetic', 'All');
      await tester.pumpAndSettle();
      expect(browse, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'narrow Arabic dark map stays readable with enlarged text and a failed catalog',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tiles = _Tiles();
      var attempts = 0;
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.6),
            ),
            child: SingleChildScrollView(
              child: RestaurantMap(
                query: '',
                category: 'All',
                onBrowse: () {},
                tileProvider: tiles,
                source: () => attempts++ == 0
                    ? Stream.error(StateError('offline'))
                    : Stream.value(catalog([addressOnly], cached: true)),
              ),
            ),
          ),
          language: 'ar',
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(RestaurantMap)));
      expect(find.text(l.mapRestaurantsError), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(FlutterMap))),
        TextDirection.ltr,
      );
      await tester.tap(find.text(l.retry));
      await tester.pumpAndSettle();
      expect(find.text(l.mapCachedRestaurants), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'one pin centers the map and tile failures can retry without losing the camera',
    (tester) async {
      final tiles = _RetryTiles();
      await tester.pumpWidget(
        _app(
          RestaurantMapSurface(
            pins: filterRestaurantMap([coffee], '', 'All').pins,
            selected: null,
            onPin: (_) {},
            onDismiss: () {},
            tileProvider: tiles,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final camera = _camera(tester);
      expect(camera.camera.center, const LatLng(31.21, 29.94));
      expect(camera.camera.zoom, 15);
      final l = AppLocalizations.of(tester.element(find.byType(FlutterMap)));
      expect(find.text(l.mapTilesUnavailable), findsOneWidget);
      tiles.offline = false;
      await tester.tap(find.text(l.retry));
      await tester.pumpAndSettle();
      expect(find.text(l.mapTilesUnavailable), findsNothing);
      expect(camera.camera.center, const LatLng(31.21, 29.94));
      expect(_pin('coffee'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'map pans without moving Explore scroll; adjacent content scrolls normally',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _app(
          ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 90, child: Text('Explore controls')),
              RestaurantMapSurface(
                pins: const [],
                selected: null,
                onPin: (_) {},
                onDismiss: () {},
                tileProvider: _Tiles(),
              ),
              const SizedBox(height: 650),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final camera = _camera(tester);
      final center = camera.camera.center;
      await tester.drag(find.byType(FlutterMap), const Offset(0, -130));
      await tester.pumpAndSettle();
      expect(camera.camera.center, isNot(center));
      expect(scroll.offset, 0);
      await tester.dragFrom(const Offset(410, 76), const Offset(0, -62));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
