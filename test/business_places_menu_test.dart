import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_place_card.dart';
import 'package:dishcrave_flutter/business_menu_widgets.dart';
import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/restaurant_profile_screen.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _restaurant = RestaurantProfileData('real-starbucks', {
  'name': 'starbucks',
  'category': 'Café',
  'address': 'Alexandria, Egypt',
  'verificationStatus': 'approved',
  'managerUids': ['owner'],
  'coverId': 'cover',
  'logoId': 'logo',
  'menuItems': [
    {
      'id': 'flat-white',
      'name': 'Flat white',
      'category': 'Coffee',
      'priceCents': 12050,
      'currency': 'EGP',
    },
  ],
});

class _Repository extends Fake implements RestaurantProfileRepository {
  final savedStates = StreamController<bool>.broadcast();
  int saves = 0;
  String? savedRestaurant;
  @override
  Stream<bool> saved(String id, String uid) => savedStates.stream;
  @override
  Future<void> save(String id, String uid, bool selected) async {
    saves++;
    savedRestaurant = id;
    savedStates.add(selected);
  }

  @override
  Stream<RestaurantProfileData?> restaurant(String id) =>
      Stream.value(_restaurant);
  @override
  Future<void> metric(String id, String uid, String kind) async {}
  @override
  Stream<List<RestaurantFeedback>> feedback(String id, int limit) =>
      Stream.value([]);
  @override
  Stream<List<Never>> authoredPosts(String id, int limit) => Stream.value([]);
  @override
  Stream<List<Never>> mentions(String id, int limit) => Stream.value([]);
  @override
  Future<PostGridPage> storyPage(
    String restaurantId, {
    required bool authored,
    required FeedDirection direction,
    FeedCursor? boundary,
  }) async => (posts: <Never>[], first: null, last: null, hasMore: false);
}

Widget _image(String id, BoxFit fit, int? width) =>
    ColoredBox(color: const Color(0xffd2d8d3), child: Text(id));
void main() {
  test('real Starbucks matches Places search and the Coffee category without a fake restaurant entry', () {
    expect(matchesBusinessPlace(_restaurant, 'star', 'All'), isTrue);
    expect(matchesBusinessPlace(_restaurant, 'Alexandria', 'Coffee'), isTrue);
    expect(matchesBusinessPlace(_restaurant, '', 'Burgers'), isFalse);
  });
  for (final language in ['en', 'ar']) {
    testWidgets(
      'Starbucks place card opens its real profile and save never opens the card $language',
      (tester) async {
        final repo = _Repository(),
            store = SocialStore()..profileUserId = 'viewer';
        var opened = 0;
        addTearDown(repo.savedStates.close);
        addTearDown(store.dispose);
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              locale: Locale(language),
              theme: dishcraveTheme(Brightness.dark),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BusinessPlaceCard(
                    _restaurant,
                    repository: repo,
                    imageBuilder: _image,
                    onOpen: () => opened++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        repo.savedStates.add(false);
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(BusinessPlaceCard)),
        );
        expect(find.byIcon(Icons.verified), findsOneWidget);
        expect(find.text('cover'), findsOneWidget);
        expect(find.text('logo'), findsOneWidget);
        await tester.tap(find.byTooltip(l.placesSave('starbucks')));
        await tester.pumpAndSettle();
        expect(repo.savedRestaurant, 'real-starbucks');
        expect(repo.saves, 1);
        expect(opened, 0);
        expect(find.byTooltip(l.placesUnsave('starbucks')), findsOneWidget);
        await tester.tap(find.text('cover'));
        expect(opened, 1);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'the public restaurant menu shows saved dishes and EGP prices $language',
      (tester) async {
        final repo = _Repository(),
            store = SocialStore()..profileUserId = 'viewer';
        addTearDown(repo.savedStates.close);
        addTearDown(store.dispose);
        Future<void> noop(RestaurantProfileData r) async {}
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              locale: Locale(language),
              theme: dishcraveTheme(Brightness.light),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: RestaurantProfileScreen(
                id: _restaurant.id,
                repository: repo,
                imageBuilder: _image,
                onEdit: noop,
                onDashboard: noop,
                onManageMedia: noop,
                onReview: noop,
                onFollowers: noop,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        repo.savedStates.add(false);
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(RestaurantProfileScreen)),
        );
        await tester.scrollUntilVisible(
          find.text(l.bizMenu),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(l.bizMenu));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(BusinessMenuRow),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Flat white'), findsOneWidget);
        expect(find.textContaining(l.msCurrency), findsOneWidget);
        expect(find.text(l.rpNoMenu), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
