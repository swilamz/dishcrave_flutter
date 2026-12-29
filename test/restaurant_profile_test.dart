import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/cloud_social.dart';
import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_media_viewer.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/restaurant_profile_screen.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

class _Cloud extends Fake implements CloudSocial {}

class _Store extends SocialStore {
  _Store() {
    profileUserId = 'viewer';
  }
  @override
  CloudSocial get cloudSocial => _Cloud();
  List<RestaurantProfileData> memberships = [];
  @override
  List<RestaurantProfileData> get managedBusinesses => memberships;
  bool fail = false;
  int calls = 0;
  Completer<void>? pending;
  @override
  Future<void> followCloud(String id, {bool restaurant = false}) async {
    calls++;
    if (pending != null) await pending!.future;
    if (fail) return; // Real store restores state after a failed request.
    followedRestaurants.contains(id)
        ? followedRestaurants.remove(id)
        : followedRestaurants.add(id);
    notifyListeners();
  }
}

class _Repository implements RestaurantProfileRepository {
  final rows = StreamController<RestaurantProfileData?>.broadcast();
  final saves = StreamController<bool>.broadcast();
  final storyUpdates = StreamController<List<FoodPost>>.broadcast();
  int listeners = 0, savesSent = 0;
  int authoredPostQueries = 0;
  final mentionBoundaries = <FeedCursor?>[];
  final metrics = <String>[];
  bool failSave = false, failMetric = false;
  Completer<void>? pendingSave;
  List<RestaurantFeedback> feedbackRows = [];
  List<FoodPost> postRows = [];
  List<FoodPost> restaurantPosts = [];
  bool failReviews = false, failMentions = false;
  @override
  Stream<RestaurantProfileData?> restaurant(String id) {
    listeners++;
    return rows.stream.map((row) => row);
  }

  @override
  Stream<bool> saved(String id, String uid) => saves.stream;
  @override
  Stream<List<RestaurantFeedback>> feedback(String id, int limit) => failReviews
      ? Stream.error(StateError('offline'))
      : Stream.value(feedbackRows.take(limit).toList());
  @override
  Stream<List<FoodPost>> authoredPosts(String id, int limit) =>
      Stream.value(restaurantPosts.take(limit).toList());

  @override
  Stream<List<FoodPost>> mentions(String id, int limit) => failMentions
      ? Stream.error(StateError('offline'))
      : Stream.value(postRows.take(limit).toList());

  @override
  Future<PostGridPage> storyPage(
    String restaurantId, {
    required bool authored,
    required FeedDirection direction,
    FeedCursor? boundary,
  }) async {
    if (authored) {
      authoredPostQueries++;
    } else {
      mentionBoundaries.add(boundary);
      if (failMentions) throw StateError('offline');
    }
    final older = direction == FeedDirection.older;
    final rows = [
      for (final post in authored ? restaurantPosts : postRows)
        (
          cursor: FeedCursor(
            (post.createdAt?.millisecondsSinceEpoch ?? 0) ~/ 1000,
            0,
            post.id,
          ),
          post: authored || post.authorRestaurantId == null ? post : null,
        ),
    ]..sort((a, b) => a.cursor.compareTo(b.cursor));
    return readFilteredPostPage(
      direction: direction,
      boundary: boundary,
      pageSize: 6,
      batchSize: 12,
      read: (after, limit) async => (older ? rows.reversed : rows)
          .where(
            (row) =>
                after == null ||
                (older
                    ? row.cursor.compareTo(after) < 0
                    : row.cursor.compareTo(after) > 0),
          )
          .take(limit)
          .toList(),
    );
  }

  @override
  Stream<List<FoodPost>> watchStories(
    String restaurantId,
    List<String> ids, {
    required bool authored,
  }) => storyUpdates.stream.map(
    (posts) => posts.where((post) => ids.contains(post.id)).toList(),
  );
  @override
  Future<void> save(String id, String uid, bool selected) async {
    savesSent++;
    if (pendingSave != null) await pendingSave!.future;
    if (failSave) throw StateError('offline');
    saves.add(selected);
  }

  @override
  Future<void> metric(String id, String uid, String kind) async {
    metrics.add(kind);
    if (failMetric) throw StateError('offline');
  }

  Future<void> close() async {
    await rows.close();
    await saves.close();
    await storyUpdates.close();
  }
}

Map<String, dynamic> data({bool owner = false, bool verified = true}) => {
  'name': 'Starbucks',
  'description': 'this is starbucks',
  'category': 'Café',
  'address': 'Alexandria, Egypt',
  'location': 'Alexandria, Egypt',
  'logoId': 'logo',
  'coverId': 'cover',
  'photoIds': ['photo1', 'photo2', 'photo3'],
  'menuIds': ['menu1', 'menu2'],
  'managerUids': [owner ? 'viewer' : 'owner'],
  'followerCount': 1,
  'verificationStatus': verified ? 'approved' : 'pending',
};
Widget image(String id, BoxFit fit, int? width) => ColoredBox(
  color: const Color(0xffd5d6ce),
  child: Center(child: Text(id, textDirection: TextDirection.ltr)),
);
Future<void> _mount(
  WidgetTester tester,
  _Repository repo,
  _Store store, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
  double width = 402,
  double scale = 1,
  bool owner = false,
  bool verified = true,
  Future<bool> Function(Uri)? directions,
  List<String>? routes,
  Map<String, dynamic>? fields,
}) async {
  tester.view.physicalSize = Size(width, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(repo.close);
  addTearDown(store.dispose);
  if (owner) {
    store.memberships = [
      RestaurantProfileData('restaurant', data(owner: true)),
    ];
  }
  Future<void> route(String name) async {
    routes?.add(name);
  }

  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: dishcraveTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RestaurantProfileScreen(
          id: 'restaurant',
          repository: repo,
          imageBuilder: image,
          avatarBuilder: (_, name) =>
              CircleAvatar(child: Text(name.characters.first)),
          engagementBuilder: (_) => const Text('2 likes · 1 comment'),
          openDirections: directions,
          onPost: (_) => route('post'),
          onEdit: (_) => route('edit'),
          onDashboard: (_) => route('dashboard'),
          onManageMedia: (_) => route('media'),
          onReview: (_) => route('review'),
          onFollowers: (_) => route('followers'),
        ),
      ),
    ),
  );
  await tester.pump();
  repo.rows.add(
    RestaurantProfileData.public(
      'restaurant',
      fields ?? data(owner: owner, verified: verified),
    ),
  );
  await tester.pump();
  repo.saves.add(false);
  await tester.pumpAndSettle();
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Community feedback survives two round trips through Menu',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, repo, _Store());
      final l = AppLocalizations.of(
        tester.element(find.byType(RestaurantProfileScreen)),
      );
      await _reach(tester, find.text(l.rpNoFeedbackBody));
      for (var visit = 0; visit < 2; visit++) {
        await tester.ensureVisible(find.text(l.bizMenu));
        await tester.tap(find.text(l.bizMenu));
        await tester.pumpAndSettle();
        expect(find.text(l.rpNoFeedbackBody), findsNothing);
        await tester.ensureVisible(find.text(l.rpCommunity));
        await tester.tap(find.text(l.rpCommunity));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(l.rpNoFeedbackBody), findsOneWidget);
      }
    },
  );

  for (final locale in ['en', 'ar']) {
    for (final width in [320.0, 820.0]) {
      testWidgets('Empty community spacing $locale $width', (tester) async {
        final repo = _Repository();
        await _mount(
          tester,
          repo,
          _Store(),
          locale: locale,
          width: width,
          scale: 1.5,
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(RestaurantProfileScreen)),
        );
        await _reach(tester, find.text(l.rpNoFeedbackBody));
        final tab = find.ancestor(
          of: find.text(l.rpCommunity),
          matching: find.byType(InkWell),
        );
        expect(tester.getSize(tab).height, inInclusiveRange(48, 68));
        await _reach(tester, find.text(l.bizMentions));
        final gap = tester.getTopLeft(find.text(l.bizMentions)).dy -
            tester.getBottomLeft(find.text(l.rpNoFeedbackBody)).dy;
        expect(gap, inInclusiveRange(16, 32));
        expect(tester.takeException(), isNull);
      });
    }
    for (final tone in Brightness.values) {
      testWidgets(
        'customer distribution, unrated and live replacement $locale $tone',
        (tester) async {
          final repo = _Repository();
          await _mount(
            tester,
            repo,
            _Store(),
            locale: locale,
            brightness: tone,
            width: 320,
            scale: 1.25,
            fields: {
              ...data(),
              'customerRating': {
                'count': 0,
                'average': null,
                'distribution': [0, 0, 0, 0, 0],
              },
            },
          );
          final l = AppLocalizations.of(
            tester.element(find.byType(RestaurantProfileScreen)),
          );
          expect(find.text(l.restaurantUnrated), findsWidgets);
          repo.rows.add(
            RestaurantProfileData.public('restaurant', {
              ...data(),
              'customerRating': {
                'count': 10,
                'average': 4.2,
                'distribution': [0, 1, 1, 3, 5],
              },
            }),
          );
          await tester.pumpAndSettle();
          expect(find.text(l.restaurantRatingCount(10)), findsWidgets);
          await _reach(tester, find.text(l.rpNoFeedback));
          expect(
            tester
                .widgetList<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator),
                )
                .map((w) => w.value),
            [.5, .3, .1, .1, 0],
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test('public projection cannot confer manager privileges and uses reviewed Place ID evidence', () {
    final projected = <String, dynamic>{
      ...data(owner: true),
      'claimable': true,
      'ownerUid': 'viewer',
      'privateNotes': 'secret',
      'googlePlaceId': 'checked-place-id',
      'placeIdEvidenceVerified': true,
      'placeIdEvidence': {
        'precision': 'branch',
        'address': 'Alexandria, Egypt',
        'placeId': 'checked-place-id',
        'sourceUrl': 'https://example.test/branch',
        'checkedAt': '2025-01-01',
        'sourceType': 'official_locator',
        'confidence': 'high',
      },
    };
    final restaurant = RestaurantProfileData.public('id', projected);
    expect(restaurant.values.keys, isNot(contains('ownerUid')));
    expect(restaurant.values.keys, isNot(contains('managerUids')));
    expect(restaurant.values.keys, isNot(contains('privateNotes')));
    expect(restaurant.canManage('viewer'), isFalse);
    expect(restaurant.claimable, isTrue);
    expect(
      restaurant.directionsUri?.queryParameters['destination_place_id'],
      'checked-place-id',
    );
    final unreviewed = RestaurantProfileData.public('id', {
      ...projected,
      'claimable': false,
      'placeIdEvidenceVerified': false,
    });
    expect(unreviewed.claimable, isFalse);
    expect(
      unreviewed.directionsUri?.queryParameters['destination_place_id'],
      isNull,
    );
  });

  test(
    'verification, membership, media references and genuine map destination',
    () {
      final r = RestaurantProfileData('id', data());
      expect(r.verified, isTrue);
      expect(r.managedBy('viewer'), isFalse);
      expect(r.managedBy('owner'), isTrue);
      expect(r.directionsUri!.scheme, 'https');
      expect(
        r.directionsUri!.queryParameters['destination'],
        'Starbucks, Alexandria, Egypt',
      );
      expect(
        r.directionsUri!.queryParameters,
        isNot(contains('destination_place_id')),
      );
      expect(RestaurantProfileData('id', {}).directionsUri, isNull);
      expect(
        RestaurantProfileData('id', {'verificationStatus': 'pending'}).verified,
        isFalse,
      );
      expect(
        RestaurantProfileData('id', {
          'photoIds': ['a', '', 'a', 1],
        }).media('photoIds'),
        ['a'],
      );
    },
  );

  test('verified San Stefano Place ID selects the exact Starbucks branch', () {
    final restaurant = RestaurantProfileData('starbucks', {
      'name': 'Starbucks',
      'address':
          'San Stefano Grand Plaza Mall, El Geish Road, Alexandria, Egypt',
      'googlePlaceId': 'ChIJBc8zSy7F9RQR5mNni7V4Rxs',
      'placeIdEvidence': {
        'precision': 'branch',
        'address':
            'San Stefano Grand Plaza Mall, El Geish Road, Alexandria, Egypt',
        'placeId': 'ChIJBc8zSy7F9RQR5mNni7V4Rxs',
        'sourceUrl': 'https://example.test/branch',
        'checkedAt': '2026-11-17',
        'sourceType': 'official_locator',
        'confidence': 'high',
        'method': 'Matched the official branch locator',
        'reviewer': 'Test reviewer',
      },
    });
    final uri = restaurant.directionsUri!;
    expect(uri.host, 'www.google.com');
    expect(uri.path, '/maps/dir/');
    expect(uri.queryParameters, {
      'api': '1',
      'destination': 'Starbucks, San Stefano Grand Plaza Mall, El Geish Road, Alexandria, Egypt',
      'destination_place_id': 'ChIJBc8zSy7F9RQR5mNni7V4Rxs',
    });
  });

  test('unreviewed or mismatched Place IDs fall back to checked coordinates or address', () {
    final unreviewed = RestaurantProfileData('id', {
      'name': 'Cafe',
      'address': 'Branch address, Alexandria, Egypt',
      'googlePlaceId': 'unverified-id',
    });
    expect(unreviewed.directionsUri!.queryParameters, {
      'api': '1',
      'destination': 'Cafe, Branch address, Alexandria, Egypt',
    });

    final mismatched = RestaurantProfileData('id', {
      'name': 'Cafe',
      'address': 'Branch address, Alexandria, Egypt',
      'googlePlaceId': 'unverified-id',
      'placeIdEvidence': {
        'precision': 'branch',
        'address': 'Another branch address',
        'placeId': 'unverified-id',
        'sourceUrl': 'https://example.test/branch',
        'checkedAt': '2026-11-17',
        'sourceType': 'official_locator',
        'confidence': 'high',
        'method': 'Matched the official branch locator',
        'reviewer': 'Test reviewer',
      },
    });
    expect(
      mismatched.directionsUri!.queryParameters.containsKey(
        'destination_place_id',
      ),
      isFalse,
    );
  });
  for (final locale in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      for (final width in [320.0, 430.0]) {
        testWidgets('profile layout $locale $brightness $width', (
          tester,
        ) async {
          final repo = _Repository(), store = _Store();
          await _mount(
            tester,
            repo,
            store,
            locale: locale,
            brightness: brightness,
            width: width,
          );
          final context = tester.element(find.byType(RestaurantProfileScreen));
          final l = AppLocalizations.of(context);
          expect(
            Directionality.of(context),
            locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(find.byIcon(Icons.verified), findsOneWidget);
          expect(find.text(l.bizDashboard), findsNothing);
          expect(
            find.text(l.bizDirections),
            findsNothing,
          ); // Private analytics label removed.
          expect(find.text(l.bizFeedback), findsOneWidget);
          expect(find.text(l.rpWriteReview), findsOneWidget);
          final background = Theme.of(context).colorScheme.surface
              .computeLuminance();
          for (final label in [l.rpWriteReview, l.bizSave]) {
            final foreground = DefaultTextStyle.of(
              tester.element(find.text(label)),
            ).style.color!.computeLuminance();
            final ratio = (foreground > background
                ? (foreground + .05) / (background + .05)
                : (background + .05) / (foreground + .05));
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: '$label must stay readable in $brightness',
            );
          }
          expect(repo.metrics, ['views']);
          expect(repo.listeners, 1);
          await _reach(tester, find.text(l.bizMenu));
          await tester.tap(find.text(l.bizMenu));
          await tester.pumpAndSettle();
          await _reach(
            tester,
            find.byKey(const ValueKey('restaurant-media-0')),
          );
          final first = tester.getTopLeft(
            find.byKey(const ValueKey('restaurant-media-0')),
          );
          final second = tester.getTopLeft(
            find.byKey(const ValueKey('restaurant-media-1')),
          );
          expect(
            first.dx,
            lessThan(second.dx),
          ); // Physical menu order preserved in RTL.
          await tester.tap(find.byKey(const ValueKey('restaurant-media-0')));
          await tester.pumpAndSettle();
          expect(find.byType(RestaurantMediaViewer), findsOneWidget);
          expect(find.text(l.rpPage(1, 2)), findsOneWidget);
          final interactive = tester.widget<InteractiveViewer>(
            find.byType(InteractiveViewer).first,
          );
          interactive.transformationController!.value = Matrix4.diagonal3Values(
            2,
            2,
            1,
          );
          await tester.pump();
          expect(
            tester.widget<PageView>(find.byType(PageView)).physics,
            isA<NeverScrollableScrollPhysics>(),
          );
          interactive.transformationController!.value = Matrix4.identity();
          await tester.pump();
          await tester.drag(find.byType(PageView), const Offset(-350, 0));
          await tester.pumpAndSettle();
          expect(find.text(l.rpPage(2, 2)), findsOneWidget);
          await tester.tap(find.byTooltip(l.rpClose));
          await tester.pumpAndSettle();
          expect(find.byType(RestaurantMediaViewer), findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  for (final (width, scale, language) in [
    (320.0, 1.0, 'en'),
    (375.0, 1.0, 'en'),
    (393.0, 1.0, 'en'),
    (393.0, 1.3, 'en'),
    (430.0, 1.4, 'ar'),
    (320.0, 2.0, 'ar'),
    (320.0, 2.0, 'en'),
    (768.0, 1.0, 'en'),
  ]) {
    testWidgets('restaurant actions fit $width at $scale in $language', (
      tester,
    ) async {
      await _mount(
        tester,
        _Repository(),
        _Store(),
        width: width,
        scale: scale,
        locale: language,
      );
      final l = AppLocalizations.of(
        tester.element(find.byType(RestaurantProfileScreen)),
      );
      for (final label in [l.rpDirections, l.bizSave, l.bizFollow]) {
        final finder = find.text(label);
        await _reach(tester, finder);
        final paragraph = tester.renderObject<RenderParagraph>(finder);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: label.length),
        );
        expect(
          boxes.map((box) => box.top).toSet(),
          hasLength(1),
          reason: label,
        );
        expect(
          paragraph.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(paragraph.size.width + 1),
          reason: label,
        );
        final bounds = tester.getRect(finder);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(width));
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('large Arabic text wraps actions and bio on small phone', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    await _mount(
      tester,
      repo,
      store,
      locale: 'ar',
      brightness: Brightness.dark,
      width: 320,
      scale: 2,
      fields: {
        ...data(),
        'name': 'مطعم باسم طويل جدًا لاختبار التفاف العنوان بشكل صحيح',
        'description': List.filled(
          15,
          'وصف مطعم طويل لتجربة عرض التفاصيل',
        ).join(' '),
      },
    );
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    await _reach(tester, find.text(l.rpReadMore));
    await tester.tap(find.text(l.rpReadMore));
    await tester.pumpAndSettle();
    expect(find.text(l.rpReadLess), findsOneWidget);
    await _reach(tester, find.text(l.rpReadLess));
    await tester.tap(find.text(l.rpReadLess));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'owner management routes; no self follow/review or public metric requests',
    (tester) async {
      final repo = _Repository(), store = _Store(), routes = <String>[];
      await _mount(
        tester,
        repo,
        store,
        owner: true,
        routes: routes,
        verified: true,
      );
      final l = AppLocalizations.of(
        tester.element(find.byType(RestaurantProfileScreen)),
      );
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(find.byKey(const ValueKey('restaurant-follow')), findsNothing);
      expect(find.text(l.rpWriteReview), findsNothing);
      expect(repo.metrics, isEmpty);
      await tester.tap(find.text(l.editProfile));
      await tester.tap(find.text(l.bizDashboard));
      await tester.tap(find.byKey(const ValueKey('restaurant-followers')));
      expect(routes, ['edit', 'dashboard', 'followers']);
      repo.rows.add(
        RestaurantProfileData('restaurant', {
          ...data(owner: true),
          'name': 'Updated restaurant name',
          'logoId': 'updated-logo',
        }),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('restaurant-name')))
            .textSpan!
            .toPlainText(includePlaceholders: false),
        'Updated restaurant name',
      );
      expect(find.text('updated-logo'), findsOneWidget);
      repo.rows.add(
        RestaurantProfileData('restaurant', data(owner: true, verified: false)),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.verified), findsNothing);
      expect(find.text(l.editProfile), findsNothing);
      expect(find.text(l.bizDashboard), findsNothing);
      repo.rows.add(
        RestaurantProfileData('restaurant', {
          ...data(owner: true),
          'suspended': true,
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text(l.rpUnavailable), findsOneWidget);
      expect(find.text(l.editProfile), findsNothing);
    },
  );
  testWidgets(
    'follow/unfollow avoids duplicate taps; rolls back failure; live count',
    (tester) async {
      final repo = _Repository(), store = _Store();
      await _mount(tester, repo, store);
      final button = find.byKey(const ValueKey('restaurant-follow'));
      store.pending = Completer<void>();
      await tester.tap(button);
      await tester.pump();
      await tester.tap(button);
      expect(store.calls, 1);
      store.pending!.complete();
      await tester.pumpAndSettle();
      store.pending = null;
      expect(store.followedRestaurants, contains('restaurant'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(store.followedRestaurants, isEmpty);
      store.fail = true;
      await tester.tap(button);
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(button));
      expect(find.text(l.rpFollowError), findsOneWidget);
      repo.rows.add(
        RestaurantProfileData('restaurant', {...data(), 'followerCount': 12}),
      );
      await tester.pumpAndSettle();
      expect(find.text(l.rpFollowers(12)), findsOneWidget);
      expect(repo.listeners, 1);
    },
  );
  testWidgets('save confirmed state, duplicate guard, failure recovery', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    await _mount(tester, repo, store);
    final button = find.byKey(const ValueKey('restaurant-save'));
    repo.pendingSave = Completer<void>();
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    expect(repo.savesSent, 1);
    repo.pendingSave!.complete();
    await tester.pumpAndSettle();
    repo.pendingSave = null;
    final l = AppLocalizations.of(tester.element(button));
    expect(find.text(l.saved), findsOneWidget);
    repo.failSave = true;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(l.bizSaveError), findsOneWidget);
    expect(find.text(l.saved), findsOneWidget);
    repo.failSave = false;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(l.bizSave), findsOneWidget);
  });
  testWidgets('maps launch succeeds even when metric server is offline', (
    tester,
  ) async {
    final repo = _Repository()..failMetric = true, store = _Store();
    Uri? opened;
    await _mount(
      tester,
      repo,
      store,
      directions: (uri) async {
        opened = uri;
        return true;
      },
    );
    await tester.tap(find.byKey(const ValueKey('restaurant-directions')));
    await tester.pumpAndSettle();
    expect(opened!.queryParameters['destination'], contains('Alexandria'));
    expect(repo.metrics, contains('directions'));
    expect(tester.takeException(), isNull);
  });
  testWidgets('maps missing address and platform failures are honest', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    await _mount(
      tester,
      repo,
      store,
      fields: {...data(), 'address': '', 'location': ''},
      directions: (_) async => false,
    );
    final button = find.byKey(const ValueKey('restaurant-directions'));
    final l = AppLocalizations.of(tester.element(button));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(l.rpNoLocation), findsOneWidget);
    repo.rows.add(RestaurantProfileData('restaurant', data()));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(l.rpDirectionsError), findsOneWidget);
  });
  testWidgets('loading, unavailable, errors and retry are distinct', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    await _mount(tester, repo, store);
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    repo.rows.add(null);
    await tester.pumpAndSettle();
    expect(find.text(l.rpUnavailable), findsOneWidget);
    repo.rows.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text(l.bizLoadError), findsOneWidget);
    await tester.tap(find.text(l.retry));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.rows.add(RestaurantProfileData('restaurant', data()));
    await tester.pump();
    repo.saves.add(false);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('restaurant-name')))
          .textSpan!
          .toPlainText(includePlaceholders: false),
      'Starbucks',
    );
  });
  testWidgets('feedback errors can retry and show real review timestamp', (
    tester,
  ) async {
    final repo = _Repository()..failReviews = true, store = _Store();
    await _mount(tester, repo, store);
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    await _reach(tester, find.text(l.rpFeedbackError));
    repo.failReviews = false;
    repo.feedbackRows = [
      RestaurantFeedback('review', {
        'uid': 'reviewer',
        'name': 'Mona',
        'text': 'Lovely coffee.',
        'rating': 4,
        'details': {'taste': 5, 'value': 8, 'recommended': true},
        'createdAt': DateTime.now().subtract(const Duration(hours: 2)),
      }),
    ];
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();
    expect(find.text('Lovely coffee.'), findsOneWidget);
    expect(
      find.bySemanticsLabel(l.reviewAspectScore(l.reviewTaste, 5)),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(l.reviewAspectScore(l.reviewValue, 8)),
      findsNothing,
    );
    expect(find.text(l.reviewRecommends), findsOneWidget);
    expect(find.text('2 hours ago'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'unclaimed listing offers reviews before it requests authored posts',
    (tester) async {
      final repo = _Repository(), store = _Store(), routes = <String>[];
      await _mount(
        tester,
        repo,
        store,
        fields: {
          ...data(),
          'verificationStatus': 'unclaimed',
          'listingKind': 'unclaimed',
          'managerUids': <String>[],
        },
        routes: routes,
      );
      final l = AppLocalizations.of(
        tester.element(find.byType(RestaurantProfileScreen)),
      );
      final writeReview = find.text(l.rpWriteReview);
      await _reach(tester, writeReview);
      await tester.tap(writeReview);
      expect(routes, ['review']);
      expect(repo.authoredPostQueries, 0);

      repo.rows.add(RestaurantProfileData('restaurant', data()));
      await tester.pumpAndSettle();
      expect(repo.authoredPostQueries, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('real tagged post preview opens the existing post route', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store(), routes = <String>[];
    repo.postRows = [
      FoodPost(
        id: 'tagged',
        author: 'mona',
        authorName: 'Mona',
        caption: 'Our morning coffee',
        category: 'Coffee',
        businessRestaurantId: 'restaurant',
        media: 'local-media:coffee',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
    ];
    await _mount(tester, repo, store, routes: routes);
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    await _reach(tester, find.text(l.rpViewPost));
    expect(find.text('Our morning coffee'), findsOneWidget);
    expect(find.text('2 hours ago'), findsOneWidget);
    await tester.tap(find.text(l.rpViewPost));
    expect(routes, ['post']);
    expect(tester.takeException(), isNull);
  });
  testWidgets('customer mentions page by cursor and reflect server deletions', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    final timestamp = DateTime.now().subtract(const Duration(hours: 1));
    FoodPost story(String id, {bool business = false}) => FoodPost(
      id: id,
      author: 'mona',
      authorName: 'Mona',
      authorRestaurantId: business ? 'restaurant' : null,
      businessRestaurantId: 'restaurant',
      caption: 'Coffee story $id',
      category: 'Coffee',
      media: 'assets/food/coffee.jpg',
      createdAt: timestamp,
    );
    final business = story('business', business: true);
    repo.postRows = [business, for (var i = 8; i > 0; i--) story('$i')];
    repo.restaurantPosts = [business];
    await _mount(tester, repo, store);
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    expect(repo.mentionBoundaries, [null]);
    await _reach(tester, find.text('Coffee story 8'));
    expect(find.text('Coffee story business'), findsNothing);
    final more = find.text(l.rpMorePosts);
    await _reach(tester, more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(repo.mentionBoundaries.last?.id, '3');
    final secondPage = find.text('Coffee story 2');
    await _reach(tester, secondPage);
    expect(find.text('Coffee story 1'), findsOneWidget);
    repo.postRows.removeWhere((row) => row.id == '2');
    repo.storyUpdates.add(repo.postRows);
    await tester.pumpAndSettle();
    expect(secondPage, findsNothing);
    final previous = find.byTooltip(
      MaterialLocalizations.of(
        tester.element(find.byType(RestaurantProfileScreen)),
      ).previousPageTooltip,
    );
    await _reach(tester, previous);
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(repo.mentionBoundaries.last?.id, '2');
    await _reach(tester, find.text('Coffee story 8'));
    // The branded post has its own grid below customer content.
    await _reach(tester, find.byKey(const ValueKey('grid-business')));
    expect(find.text(l.restaurantOwnStories), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo grid opens selected photo and handles an empty gallery', (
    tester,
  ) async {
    final repo = _Repository(), store = _Store();
    await _mount(tester, repo, store);
    final l = AppLocalizations.of(
      tester.element(find.byType(RestaurantProfileScreen)),
    );
    await _reach(tester, find.text(l.bizPhotos));
    await tester.tap(find.text(l.bizPhotos));
    await tester.pumpAndSettle();
    final photo = find.byKey(const ValueKey('restaurant-media-1'));
    await _reach(tester, photo);
    await tester.tap(photo);
    await tester.pumpAndSettle();
    expect(find.text(l.rpPage(2, 3)), findsOneWidget);
    await tester.tap(find.byTooltip(l.rpClose));
    await tester.pumpAndSettle();
    repo.rows.add(
      RestaurantProfileData('restaurant', {...data(), 'photoIds': <String>[]}),
    );
    await tester.pumpAndSettle();
    expect(find.text(l.rpNoPhotos), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
