import 'dart:convert';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/guest_discovery.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/public_discovery_client.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _listing = {
  'id': 'harbor-cafe',
  'name': 'Harbor Café',
  'nameAr': 'مقهى الميناء',
  'verificationStatus': 'unclaimed',
  'category': 'Coffee',
  'address': 'Example branch address',
  'latitude': 31.2,
  'longitude': 29.9,
  'locationEvidenceVerified': true,
  'locationEvidence': {
    'precision': 'branch',
    'address': 'Example branch address',
    'latitude': 31.2,
    'longitude': 29.9,
    'sourceUrl': 'https://public.example.test/branch',
    'checkedAt': '2026-11-17',
    'sourceType': 'official_locator',
    'confidence': 'high',
  },
  'menuCoverage': 'partial',
  'menuScope': 'brand',
  'menuVerifiedAt': '2026-11-17',
  'menuUpdatedAt': '2026-11-16',
  'menuSourceUrl': 'https://public.example.test/menu',
  'hours': '10:00–20:00',
  'hoursEvidence': {
    'hours': '10:00–20:00',
    'sourceUrl': 'https://public.example.test/hours',
    'checkedAt': '2026-11-17',
  },
  'research': {
    'researchedAt': '2026-11-17',
    'sources': [
      {'url': 'https://public.example.test/listing'},
    ],
  },
  'ownerUid': 'unrenderable-owner',
  'logoId': 'private-logo',
};

class _Auth extends UnconfiguredAuthRepository {
  int logins = 0;
  @override
  Future<AuthSession> login(String email, String password) async {
    logins++;
    return const AuthSession('test-user', 'Test');
  }
}

PublicDiscoveryClient _client({required List<Uri> requests}) =>
    PublicDiscoveryClient(
      base: Uri.parse('https://public.example.test'),
      client: MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.headers.containsKey('Authorization'), isFalse);
        requests.add(request.url);
        final path = request.url.path;
        final Object payload;
        if (path == '/v1/discovery/restaurants') {
          payload = request.url.hasQuery
              ? {
                  'restaurants': [_listing],
                  'next': null,
                }
              : {'restaurants': [], 'next': 'filtered-cursor'};
        } else if (path == '/v1/discovery/restaurants/harbor-cafe') {
          payload = {
            'restaurant': {
              ..._listing,
              'menuItems': [
                {
                  'id': 'espresso',
                  'name': 'Espresso',
                  'priceCents': 5000,
                  'currency': 'EGP',
                },
              ],
            },
            'reviews': [
              {
                'rating': 4,
                'text': 'Ristretto tasted good.',
                'uid': 'private-reviewer',
                'createdAt': '2026-11-17',
              },
            ],
          };
        } else {
          return http.Response('{}', 404);
        }
        return http.Response(
          jsonEncode(payload),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

void main() {
  test('public client follows filtered boundaries and keeps protected fields out of the model', () async {
    final requests = <Uri>[];
    final client = _client(requests: requests);
    addTearDown(client.close);
    final catalog = client.catalog();
    addTearDown(catalog.dispose);
    await catalog.loadMore();
    expect(catalog.rows, isEmpty);
    expect(catalog.complete, isFalse);
    await catalog.loadMore();
    expect(requests.last.queryParameters, {'after': 'filtered-cursor'});
    expect(catalog.rows!.single.id, 'harbor-cafe');
    final result = await client.detail('harbor-cafe');
    expect(result.restaurant.values['ownerUid'], isNull);
    expect(result.restaurant.logo, isEmpty);
    expect(result.restaurant.locationConfirmed, isTrue);
    expect(result.restaurant.coordinates?.latitude, 31.2);
    expect(result.reviews, [
      (
        rating: 4,
        text: 'Ristretto tasted good.',
        createdAt: DateTime(2026, 11, 17),
      ),
    ]);
  });

  testWidgets(
    'pulling the directory refreshes the current search with the Home spinner',
    (tester) async {
      final requests = <Uri>[];
      final client = _client(requests: requests);
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: dishcraveTheme(Brightness.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GuestDiscovery(client: client, auth: _Auth()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Harbor');
      await tester.pump(const Duration(milliseconds: 300));
      expect(requests, hasLength(2));
      expect(find.text('Refresh directory'), findsNothing);
      final pull = await tester.startGesture(const Offset(140, 310));
      await pull.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));
      await pull.moveBy(const Offset(0, 230));
      await tester.pump();
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      await pull.up();
      await tester.pumpAndSettle();
      expect(requests.skip(2), orderedEquals(requests.take(2)));
      expect(find.text('Harbor'), findsOneWidget);
      expect(find.text('Harbor Café'), findsOneWidget);
      expect(find.byType(CupertinoActivityIndicator), findsNothing);
    },
  );

  testWidgets(
    'Arabic dark guest discovery browses menus and preserves search on cancelling sign-in',
    (tester) async {
      final requests = <Uri>[];
      final client = _client(requests: requests);
      addTearDown(client.close);
      final auth = _Auth();
      await tester.pumpWidget(
        MaterialApp(
          theme: dishcraveTheme(Brightness.dark),
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GuestDiscovery(client: client, auth: auth),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(requests, hasLength(2));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final l = AppLocalizations.of(tester.element(find.byType(SearchBar)));
      await tester.enterText(find.byType(TextField), 'مَقْهَى الميناء');
      await tester.pump(const Duration(milliseconds: 230));
      await tester.tap(find.text('مقهى الميناء'));
      await tester.pumpAndSettle();
      expect(find.text('Espresso'), findsOneWidget);
      expect(find.text('Ristretto tasted good.'), findsOneWidget);
      expect(find.text(l.dirUnclaimed), findsOneWidget);
      expect(find.text(l.listingLocationConfirmed), findsOneWidget);
      expect(find.text(l.dirPartialMenu), findsOneWidget);
      expect(find.text(l.dirBrandMenuHint), findsOneWidget);
      expect(find.text(l.dirSource), findsOneWidget);
      expect(find.text(l.listingHoursUnconfirmed), findsNothing);
      await tester.tap(find.text(l.bizSave));
      await tester.pumpAndSettle();
      expect(find.text(l.guestSaveSignIn), findsOneWidget);
      await tester.tap(find.text(l.cancel));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'مَقْهَى الميناء',
      );
      expect(auth.logins, 0);
      expect(requests, hasLength(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'successful guest sign-in returns the restaurant and exact write intent',
    (tester) async {
      final client = _client(requests: []);
      addTearDown(client.close);
      GuestDiscoveryResult? outcome;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    outcome = await Navigator.push<GuestDiscoveryResult>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            GuestDiscovery(client: client, auth: _Auth()),
                      ),
                    ),
                child: const Text('Browse fixture'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Browse fixture'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final l = AppLocalizations.of(tester.element(find.byType(SearchBar)));
      await tester.tap(find.text('Harbor Café'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.rpWriteReview));
      await tester.pumpAndSettle();
      expect(find.text(l.guestReviewSignIn), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, l.login));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.widgetWithText(OutlinedButton, l.login));
      await tester.tap(find.widgetWithText(OutlinedButton, l.login));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.test',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
      await tester.ensureVisible(find.widgetWithText(FilledButton, l.login));
      await tester.tap(find.widgetWithText(FilledButton, l.login));
      await tester.pumpAndSettle();
      expect(outcome?.session.userId, 'test-user');
      expect(outcome?.restaurantId, 'harbor-cafe');
      expect(outcome?.intent, RestaurantProfileIntent.review);
    },
  );
}
