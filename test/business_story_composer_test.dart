import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/account_closure_device.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business.dart';
import 'package:dishcrave_flutter/business_dashboard_repository.dart';
import 'package:dishcrave_flutter/business_dashboard_screen.dart';
import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/dish_plate_icon.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/menu_item_detail.dart';
import 'package:dishcrave_flutter/post_engagement.dart';
import 'package:dishcrave_flutter/post_management.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/relative_time.dart';
import 'package:dishcrave_flutter/restaurant_logo.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/threaded_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

RestaurantProfileData _place(
  String id,
  String name, {
  String owner = 'owner',
  String? address,
  String? productId,
  String? productName,
}) => RestaurantProfileData(id, {
  'name': name,
  'verificationStatus': 'approved',
  'ownerUid': owner,
  'managerUids': [owner],
  'address': ?address,
  if (productId != null)
    'menuItems': [
      {
        'id': productId,
        'name': productName,
        'category': 'Coffee',
        'priceCents': 3500,
      },
    ],
});

final first = _place(
  'first-cafe',
  'First Café',
  address: '1 First Street',
  productId: 'first-coffee',
  productName: 'First Cappuccino',
);
final second = _place(
  'second-cafe',
  'Second Café',
  address: '2 Second Street',
  productId: 'second-coffee',
  productName: 'Second Flat White',
);
final visited = _place('visited-cafe', 'Visited Café', owner: 'other');
const photo = PostMedia('assets/food/coffee.jpg');

class _Store extends SocialStore {
  _Store({bool business = true, super.remotePosts}) {
    profileUserId = 'owner';
    accountKind = business ? 'business' : 'reviewer';
    selected = business ? first.id : null;
  }

  String? selected;
  List<RestaurantProfileData> memberships = [first, second];
  final attempted = <FoodPost>[];
  bool fail = false;
  Completer<bool>? confirmation;

  @override
  List<RestaurantProfileData> get managedBusinesses => memberships;
  @override
  RestaurantProfileData? get activeBusiness => managedBusiness(selected);

  @override
  void selectBusiness(String? restaurantId) => change(restaurant: restaurantId);

  void change({String? uid, String? restaurant, bool? business}) {
    if (uid != null) profileUserId = uid;
    selected = restaurant;
    if (business != null) accountKind = business ? 'business' : 'reviewer';
    notifyListeners();
  }

  @override
  Future<bool> publish(FoodPost post, {String? expectedUid}) async {
    expect(canPublishStory(expectedUid, post.authorRestaurantId), isTrue);
    attempted.add(post);
    return confirmation == null ? !fail : confirmation!.future;
  }
}

class _FeedSource extends Fake implements PostEngagementDataSource {
  @override
  Stream<EngagementTotals?> watchTotals(String postId) =>
      Stream.value((likes: 1, comments: 0, revision: 1));
  @override
  Stream<bool> watchLike(String postId, String uid) => Stream.value(false);
  @override
  Stream<bool> watchSave(String postId, String uid) => Stream.value(false);
}

class _FeedStore extends _Store {
  _FeedStore()
    : super(
        business: false,
        remotePosts: FirestorePosts(firestore: _MenuFirestore()),
      );
  final _controller = PostEngagementController(_FeedSource());

  @override
  PostEngagementController get postEngagement => _controller;
}

class _Profiles extends Fake implements RestaurantProfileRepository {
  _Profiles(this.row);
  final RestaurantProfileData row;
  @override
  Stream<RestaurantProfileData?> restaurant(String id) => Stream.value(row);
  @override
  Stream<List<FoodPost>> authoredPosts(String id, int limit) =>
      Stream.value([]);
  @override
  Stream<List<FoodPost>> mentions(String id, int limit) => Stream.value([]);
  @override
  Stream<bool> saved(String restaurantId, String uid) => Stream.value(false);
  @override
  Stream<List<RestaurantFeedback>> feedback(String id, int limit) =>
      Stream.value([
        RestaurantFeedback('review-id', {
          'name': 'Customer',
          'authorRestaurantId': 'guest-restaurant',
          'text': 'Lovely coffee',
          'rating': 5,
        }),
      ]);
  @override
  Future<void> metric(String id, String uid, String kind) async {}
}

class _Dashboard extends Fake implements BusinessDashboardRepository {
  @override
  final profiles = _Profiles(second);
  @override
  Stream<BusinessMetrics> metrics(
    String id,
    DateTime since, {
    required int days,
  }) => Stream.value(const BusinessMetrics());
  @override
  Future<BusinessPostCount> taggedCount(
    String id,
    DateTime since, {
    required int days,
  }) async => const BusinessPostCount(0, 0);
  @override
  Stream<String> reviewNote(String uid, {required String restaurantId}) =>
      Stream.value('');
  @override
  Future<List<FoodPost>> topPosts(List<FoodPost> posts) async => posts;
}

class _MenuFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _MenuCollection(path);
  @override
  DocumentReference<Map<String, dynamic>> doc(String path) =>
      _MenuDocument(path);
}

// These fixtures supply only the snapshots read by the real widgets.
// ignore: subtype_of_sealed_class
class _MenuCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _MenuCollection(this.path);
  @override
  final String path;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _MenuDocument('${this.path}/$path');
  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => this;
  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) => this;
  @override
  Query<Map<String, dynamic>> limit(int limit) => this;
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.value(_Reviews());
}

// ignore: subtype_of_sealed_class
class _MenuDocument extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _MenuDocument(this.path);
  @override
  final String path;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _MenuCollection('${this.path}/$path');
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.value(_MenuSnapshot(path));
}

// ignore: subtype_of_sealed_class
class _ServerMetadata extends Fake implements SnapshotMetadata {
  @override
  bool get isFromCache => false;
}

// ignore: subtype_of_sealed_class
class _MenuSnapshot extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  _MenuSnapshot(this.path);
  @override
  SnapshotMetadata get metadata => _ServerMetadata();
  final String path;
  @override
  String get id => path.split('/').last;
  @override
  bool get exists => true;
  @override
  Map<String, dynamic> data() => path.contains('/menuItemStats/')
      ? {'count': 1, 'average': 5}
      : {
          ...visited.values,
          'menuItems': [
            {
              'id': 'coffee',
              'name': 'Espresso',
              'category': 'Coffee',
              'priceCents': 4800,
            },
          ],
        };
}

class _Reviews extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => [_Review()];
}

// ignore: subtype_of_sealed_class
class _Review extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  @override
  String get id => 'customer-review';
  @override
  Map<String, dynamic> data() => {
    'name': 'Diner',
    'authorRestaurantId': 'guest-restaurant',
    'text': 'Great espresso',
    'rating': 5,
  };
}

FirestorePosts _communityPosts() => FirestorePosts(
  firestore: _MenuFirestore(),
  media: LocalMediaClient(
    baseUrl: 'https://media.example.test',
    userId: () => 'viewer',
    token: () async => 'fixture',
    streamClient: () => MockClient((request) async {
      expect(request.url.path, '/v1/community/watch');
      final row = _Review();
      final line = jsonEncode({
        'docs': [
          {'id': row.id, 'data': row.data()},
        ],
      });
      return http.Response('$line\n', 200);
    }),
  ),
);

Widget _app(
  _Store store,
  Widget child, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) => SocialScope(
  store: store,
  child: MaterialApp(
    locale: Locale(language),
    theme: dishcraveTheme(brightness),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: child,
  ),
);

Future<void> _reach(
  WidgetTester tester,
  Finder target, {
  Finder? scrollable,
}) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: scrollable ?? find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

final _caption = find.widgetWithText(TextField, 'Your story');
final _firstDraft = '${storyDraftPrefix('owner')}business.first-cafe';
final _secondDraft = '${storyDraftPrefix('owner')}business.second-cafe';
final _personalDraft = '${storyDraftPrefix('owner')}personal';
final _otherDraft = '${storyDraftPrefix('other')}personal';
String _draft(String? author, String caption) => jsonEncode({
  'authorRestaurantId': author,
  'caption': caption,
  'id': 'post-existing-draft',
  'media': [photo.toJson()],
});

Widget _composer({String? restaurantId, VoidCallback? onPublished}) => Scaffold(
  body: CreateScreen(
    businessAuthor: restaurantId == null
        ? null
        : (uid: 'owner', restaurantId: restaurantId),
    mediaPicker: (_) async => [photo],
    onPublished: onPublished ?? () {},
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('expired staged media is uploaded again without changing business authorship or draft ID', () async {
    var uploads = 0;
    final bodies = <Map<String, dynamic>>[];
    final media = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => 'owner',
      token: () async => 'signed',
      uploadClient: () => MockClient((request) async {
        expect(request.url.queryParameters, {
          'postId': 'post-expired-media',
          'slot': '0',
        });
        expect(request.headers['Authorization'], 'Bearer signed');
        expect(request.bodyBytes, isNotEmpty);
        return http.Response(
          jsonEncode({'mediaId': 'upload-${++uploads}'}),
          201,
        );
      }),
      client: MockClient((request) async {
        if (request.url.path == '/health') return http.Response('{}', 200);
        expect(request.url.path, '/v1/posts/post-expired-media/publish');
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return bodies.length == 1
            ? http.Response(
                '{"error":"Attachments unavailable","errorCode":"story_media_unavailable"}',
                403,
              )
            : http.Response('{"published":true}', 200);
      }),
    );
    final remote = FirestorePosts(firestore: _MenuFirestore(), media: media);
    final post = FoodPost(
      id: 'post-expired-media',
      author: 'owner',
      authorRestaurantId: second.id,
      caption: 'Fresh coffee',
      category: 'Coffee',
      location: 'Client location',
      businessMenuItemId: 'second-coffee',
      attachments: [photo],
    );
    await expectLater(
      remote.publish(post, (_) {}, expectedUid: 'owner'),
      throwsA(isA<MediaFailure>()),
    );
    await remote.publish(post, (_) {}, expectedUid: 'owner');
    expect(uploads, 2);
    expect(bodies.map((body) => body['mediaIds']), [
      ['upload-1'],
      ['upload-2'],
    ]);
    for (final body in bodies) {
      expect(body['authorRestaurantId'], second.id);
      expect(body['businessRestaurantId'], isNull);
      expect(body['businessMenuItemId'], 'second-coffee');
      expect(body['location'], '');
    }
  });

  for (final language in ['en', 'ar']) {
    testWidgets(
      'Story comment preview stays compact and tappable in $language',
      (tester) async {
        final store = _Store(business: false, remotePosts: _communityPosts());
        addTearDown(store.dispose);
        final post = FoodPost(
          id: 'story',
          author: 'owner',
          caption: 'Coffee',
          category: 'Coffee',
          attachments: [photo],
        );
        var opened = false;
        await tester.pumpWidget(
          _app(
            store,
            Scaffold(
              body: Column(
                children: [
                  CommentPreview(post, count: 2, onOpen: () => opened = true),
                ],
              ),
            ),
            language: language,
          ),
        );
        await tester.pumpAndSettle();
        final preview = tester.getRect(find.byType(CommentPreview));
        final comment = tester.getRect(
          find.textContaining('Great espresso', findRichText: true),
        );
        final link = tester.getRect(
          find
              .descendant(
                of: find.byType(CommentPreview),
                matching: find.byType(Text),
              )
              .last,
        );
        expect(preview.height, greaterThanOrEqualTo(44));
        expect(comment.top - preview.top, inInclusiveRange(0, 4));
        expect(link.top - comment.bottom, inInclusiveRange(0, 3));
        expect(preview.bottom - link.bottom, inInclusiveRange(0, 8));
        await tester.tapAt(link.center);
        expect(opened, isTrue);
      },
    );
    testWidgets(
      'scrolling past a tagged post keeps the next post stable in $language',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(393, 852);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = _FeedStore();
        addTearDown(store.dispose);
        final active = ValueNotifier(true);
        addTearDown(active.dispose);
        final post = FoodPost(
          id: 'tagged',
          author: 'owner',
          businessRestaurantId: visited.id,
          caption: 'Coffee',
          category: 'Coffee',
          attachments: [photo],
        );
        await tester.pumpWidget(
          _app(
            store,
            Scaffold(
              body: ListView(
                children: [
                  ValueListenableBuilder(
                    valueListenable: active,
                    builder: (_, visible, _) =>
                        PostCard(post, engagementActive: visible),
                  ),
                  const Text('Next post'),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
            language: language,
          ),
        );
        await tester.pumpAndSettle();
        final next = find.text('Next post', skipOffstage: false);
        final scroll = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final top = tester.getTopLeft(next).dy + scroll.pixels;
        for (final offset in [4.0, -6.0, -18.0, 8.0, 30.0, -2.0, 6.0]) {
          scroll.jumpTo(top - offset);
          await tester.pump();
          active.value = offset > 0;
          for (var frame = 0; frame < 3; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(tester.getTopLeft(next).dy, closeTo(offset, 0.1));
            expect(
              find.text(visited.name, skipOffstage: false),
              findsOneWidget,
            );
          }
        }
      },
    );

    testWidgets(
      'post keeps venue and dish icons on separate aligned targets in $language',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = _Store(
          business: false,
          remotePosts: FirestorePosts(firestore: _MenuFirestore()),
        );
        addTearDown(store.dispose);
        Future<void> showPost(String? item) async {
          final post = FoodPost(
            id: 'tagged',
            createdAt: DateTime(2026, 11, 23),
            author: 'owner',
            businessRestaurantId: visited.id,
            businessMenuItemId: item,
            caption: 'Coffee',
            category: 'Coffee',
            attachments: [photo],
          );
          await tester.pumpWidget(
            _app(
              store,
              Scaffold(
                body: ListView(
                  children: [PostCard(post, engagementActive: false)],
                ),
              ),
              language: language,
            ),
          );
          await tester.pumpAndSettle();
        }

        await showPost('coffee');
        final name = tester.getRect(find.text(visited.name));
        final food = tester.getRect(find.text('Espresso'));
        final venue = find.widgetWithText(InkWell, visited.name);
        final dish = find.widgetWithText(InkWell, 'Espresso');
        final venueBox = tester.getRect(venue);
        final dishBox = tester.getRect(dish);
        final date = tester.getRect(find.byType(RelativeTime));
        final caption = tester.getRect(find.text('Coffee').last);
        expect(caption.top - date.bottom, inInclusiveRange(0, 6));
        expect(venueBox.top - caption.bottom, inInclusiveRange(0, 4));
        expect(venueBox.height, greaterThanOrEqualTo(44));
        expect(dishBox.height, greaterThanOrEqualTo(44));
        expect(
          find.descendant(
            of: venue,
            matching: find.byIcon(Icons.storefront_outlined),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: dish, matching: find.byType(DishPlateIcon)),
          findsOneWidget,
        );
        expect(
          tester.getRect(find.byType(PostCard)).bottom -
              tester.getRect(find.byType(CommentPreview)).bottom,
          closeTo(5, 1),
        );
        // Flutter's test font is one em per character. At 320pt the two
        // labeled targets need separate rows. At 390pt they fit side by side.
        expect(name.bottom, lessThan(food.top));
        expect(dishBox.top - venueBox.bottom, closeTo(4, 1));
        expect(
          language == 'en' ? dishBox.left : dishBox.right,
          closeTo(language == 'en' ? venueBox.left : venueBox.right, 1),
        );

        tester.view.physicalSize = const Size(390, 800);
        await tester.pumpAndSettle();
        final wideVenue = tester.getRect(venue);
        final wideDish = tester.getRect(dish);
        expect(
          tester.getCenter(find.text(visited.name)).dy,
          closeTo(tester.getCenter(find.text('Espresso')).dy, 1),
        );
        expect(wideVenue.center.dy, closeTo(wideDish.center.dy, 1));
        expect(
          language == 'en'
              ? wideDish.left - wideVenue.right
              : wideVenue.left - wideDish.right,
          closeTo(8, 1),
        );
        await showPost(null);
        expect(find.text(visited.name), findsOneWidget);
        expect(find.text('·'), findsNothing);
        expect(find.text('Espresso'), findsNothing);
      },
    );
  }

  testWidgets(
    'a business story’s product and author open their separate destinations',
    (tester) async {
      final media = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'owner',
        token: () async => 'signed',
        client: MockClient((_) async => http.Response('{"saved":true}', 200)),
      );
      final store = _Store(
        remotePosts: FirestorePosts(firestore: _MenuFirestore(), media: media),
      );
      addTearDown(store.dispose);
      final post = FoodPost(
        id: 'branded-story',
        author: 'other',
        authorRestaurantId: visited.id,
        businessMenuItemId: 'coffee',
        caption: 'Our local espresso',
        category: 'Coffee',
        attachments: [photo],
      );
      await tester.pumpWidget(
        _app(
          store,
          Scaffold(
            body: ListView(children: [PostCard(post, engagementActive: false)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(visited.name), findsNWidgets(2));
      await tester.tap(find.text(visited.name).first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RestaurantBusinessProfile>(
              find.byType(RestaurantBusinessProfile),
            )
            .id,
        visited.id,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Espresso'));
      await tester.tap(find.text('Espresso'));
      await tester.pumpAndSettle();
      final details = tester.widget<MenuItemDetail>(
        find.byType(MenuItemDetail),
      );
      expect(details.restaurantId, visited.id);
      expect(details.itemId, 'coffee');
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('Create shows a bare orange plus in $brightness', (
      tester,
    ) async {
      final store = _Store()..change(business: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        _app(
          store,
          SocialShell(onSignOut: () async {}),
          brightness: brightness,
        ),
      );
      final tab = find.byKey(const ValueKey('nav-Create'));
      final plus = find.descendant(of: tab, matching: find.byIcon(Icons.add));
      expect(
        tester.widget<Icon>(plus).color,
        dishcraveTheme(brightness).colorScheme.tertiary,
      );
      expect(
        find.descendant(of: tab, matching: find.byType(DecoratedBox)),
        findsNothing,
      );
      expect(tester.getSize(tab).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(find.text('Write restaurant review'), findsOneWidget);
    });
  }

  testWidgets(
    'central Create asks managers to choose from authorized businesses when none is selected',
    (tester) async {
      final store = _Store()..change();
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, SocialShell(onSignOut: () async {})));
      await tester.tap(find.byKey(const ValueKey('nav-Create')));
      await tester.pumpAndSettle();
      expect(find.text('Choose a restaurant you manage'), findsOneWidget);
      expect(find.byType(CreateScreen), findsNothing);
      expect(find.text(visited.name), findsNothing);
      await tester.tap(find.text(second.name));
      await tester.pumpAndSettle();
      expect(find.text('Posting as Second Café'), findsOneWidget);
    },
  );

  testWidgets(
    'business composer offers only its own products and publishes a canonical location',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        _secondDraft: _draft(second.id, 'Try our flat white'),
      });
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
      await tester.pumpAndSettle();
      expect(find.text('2 Second Street'), findsOneWidget);
      expect(
        find
            .byType(EditableText)
            .hitTestable()
            .evaluate()
            .any(
              (element) =>
                  (element.widget as EditableText).controller.text ==
                  '2 Second Street',
            ),
        isFalse,
      );
      final productField = find.byKey(const ValueKey('composer-item'));
      await _reach(tester, productField);
      expect(find.byKey(const ValueKey('composer-restaurant')), findsNothing);
      await tester.tap(productField);
      await tester.pumpAndSettle();
      expect(find.text('Second Flat White'), findsOneWidget);
      expect(find.text('First Cappuccino'), findsNothing);
      expect(find.text(visited.name), findsNothing);
      await tester.tap(find.text('Second Flat White'));
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Preview post'));
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      await _reach(
        tester,
        find.text('Publish story'),
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Publish story'));
      await tester.pumpAndSettle();
      final post = store.attempted.single;
      expect(post.authorRestaurantId, second.id);
      expect(post.businessRestaurantId, isNull);
      expect(post.businessMenuItemId, 'second-coffee');
      expect(post.location, '2 Second Street');
    },
  );

  testWidgets(
    'editing a legacy business story replaces its other restaurant tag only when saved',
    (tester) async {
      final requests = <http.Request>[];
      final media = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'owner',
        token: () async => 'signed',
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"updated":true}', 200);
        }),
      );
      final store = _Store(
        remotePosts: FirestorePosts(firestore: _MenuFirestore(), media: media),
      );
      addTearDown(store.dispose);
      final post = FoodPost(
        id: 'legacy-post',
        author: 'owner',
        authorRestaurantId: second.id,
        businessRestaurantId: visited.id,
        businessMenuItemId: 'coffee',
        location: 'Other location',
        caption: 'Legacy business story',
        category: 'Coffee',
        attachments: [photo],
      );
      await tester.pumpWidget(
        _app(
          store,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => EditPostScreen(post)),
                ),
                child: const Text('Open edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open edit'));
      await tester.pumpAndSettle();
      expect(find.text('Posting as Second Café'), findsOneWidget);
      expect(find.text('2 Second Street'), findsOneWidget);
      expect(find.text('Other location'), findsNothing);
      await _reach(tester, find.text('Tag a menu item (optional)'));
      await tester.tap(find.text('Tag a menu item (optional)'));
      await tester.pumpAndSettle();
      expect(find.text('Espresso'), findsNothing);
      await tester.tap(find.text('Second Flat White'));
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Save changes'));
      expect(
        find.textContaining('removes the previous restaurant tag'),
        findsOneWidget,
      );
      expect(requests, isEmpty);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
      expect(body.containsKey('authorRestaurantId'), isFalse);
      expect(body['location'], '');
      expect(body['businessRestaurantId'], isNull);
      expect(body['businessMenuItemId'], 'second-coffee');
      expect(find.text('Open edit'), findsOneWidget);
    },
  );

  testWidgets(
    'central Create opens the selected restaurant directly and preserves the personal menu',
    (tester) async {
      final store = _Store();
      addTearDown(store.dispose);
      store.change(restaurant: second.id);
      await tester.pumpWidget(_app(store, SocialShell(onSignOut: () async {})));
      await tester.tap(find.byKey(const ValueKey('nav-Create')));
      await tester.pumpAndSettle();
      expect(find.text('Posting as Second Café'), findsOneWidget);
      final logo = tester.widget<RestaurantLogo>(
        find.byType(RestaurantLogo).first,
      );
      expect(logo.restaurant.id, second.id);
      expect(find.text('Write restaurant review'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      store.change(business: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-Create')));
      await tester.pumpAndSettle();
      expect(find.text('Write restaurant review'), findsOneWidget);
      final l = AppLocalizations.of(
        tester.element(find.text('Write restaurant review')),
      );
      await tester.tap(find.text(l.ui24));
      await tester.pumpAndSettle();
      expect(find.byType(CreateScreen), findsOneWidget);
      expect(find.text(l.storyPostingAs(first.name)), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'business Create without a verified selection offers no customer menu or composer',
    (tester) async {
      final store = _Store()..memberships = [];
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, SocialShell(onSignOut: () async {})));
      await tester.tap(find.byKey(const ValueKey('nav-Create')));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(SocialShell)));
      expect(find.text(l.storyBusinessUnavailable), findsOneWidget);
      expect(find.text(l.ui96), findsNothing);
      expect(find.byType(CreateScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'profile Add Story binds the visited managed restaurant outside the tab shell',
    (tester) async {
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        _app(
          store,
          RestaurantBusinessProfile(
            id: second.id,
            repository: _Profiles(second),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final add = find.text('Add Story');
      await _reach(tester, add);
      expect(find.text('Edit profile'), findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Posting as Second Café'), findsOneWidget);
      expect(store.activeBusiness?.id, first.id);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(RestaurantBusinessProfile), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dashboard Add Story uses its own restaurant in a narrow Arabic dark layout',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        _app(
          store,
          Scaffold(
            body: BusinessDashboardScreen(
              id: second.id,
              viewerUid: 'owner',
              repository: _Dashboard(),
              onProfile: (_) async {},
              onEdit: (_) async {},
              onMedia: (_) async {},
              onFollowers: (_) async {},
              draftBuilder: (_) => const SizedBox(),
            ),
          ),
          language: 'ar',
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(BusinessDashboardScreen)),
      );
      await _reach(tester, find.text(l.addStory));
      await tester.tap(find.text(l.addStory));
      await tester.pumpAndSettle();
      final composer = tester.element(find.byType(CreateScreen));
      expect(Directionality.of(composer), TextDirection.rtl);
      expect(Theme.of(composer).brightness, Brightness.dark);
      expect(find.text(l.storyPostingAs(second.name)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'switching selection during preview keeps authorship pinned and waits for confirmation',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        _secondDraft: _draft(second.id, 'Second café draft'),
      });
      final store = _Store()..confirmation = Completer<bool>();
      addTearDown(store.dispose);
      var published = false;
      await tester.pumpWidget(
        _app(
          store,
          _composer(
            restaurantId: second.id,
            onPublished: () => published = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.text('Preview post');
      await _reach(tester, preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      store.change(restaurant: first.id);
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      await _reach(
        tester,
        find.text(l.publishStory),
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(l.publishStory));
      await tester.pump(const Duration(milliseconds: 500));
      expect(store.attempted.single.authorRestaurantId, second.id);
      expect(published, isFalse);
      store.confirmation!.complete(true);
      await tester.pumpAndSettle();
      expect(published, isTrue);
      expect(
        (await SharedPreferences.getInstance()).containsKey(_secondDraft),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'revoking the publishing restaurant during preview preserves the draft',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        _secondDraft: _draft(second.id, 'Keep this business draft'),
      });
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Preview post'));
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      store.memberships = [first];
      store.change(restaurant: first.id);
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      await _reach(
        tester,
        find.text(l.publishStory),
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(l.publishStory));
      await tester.pumpAndSettle();
      expect(store.attempted, isEmpty);
      final saved = (await SharedPreferences.getInstance()).getString(
        _secondDraft,
      );
      expect(jsonDecode(saved!)['caption'], 'Keep this business draft');
      expect(find.text(l.storyBusinessUnavailable), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a failed business publication retries using the same draft and author',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        _secondDraft: _draft(second.id, 'Retry this story'),
      });
      final store = _Store()..fail = true;
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      Future<void> publish() async {
        await _reach(tester, find.text(l.previewPost));
        await tester.tap(find.text(l.previewPost));
        await tester.pumpAndSettle();
        await _reach(
          tester,
          find.text(l.publishStory),
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text(l.publishStory));
        await tester.pumpAndSettle();
      }

      await publish();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(_secondDraft), isTrue);
      expect(find.text(l.storyPublishError), findsOneWidget);
      store.fail = false;
      await publish();
      expect(prefs.containsKey(_secondDraft), isFalse);
      expect(
        store.attempted.map((post) => post.id),
        List.filled(2, 'post-existing-draft'),
      );
      expect(
        store.attempted.map((post) => post.authorRestaurantId),
        List.filled(2, second.id),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'drafts remain separate and an account switch blocks the open business composer',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        _firstDraft: _draft(first.id, 'First kitchen draft'),
        _secondDraft: _draft(second.id, 'Second kitchen draft'),
        _personalDraft: _draft(null, 'Customer draft'),
        _otherDraft: _draft(null, 'Other account draft'),
      });
      final store = _Store();
      addTearDown(store.dispose);
      Future<void> mount(String? id) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(_app(store, _composer(restaurantId: id)));
        await tester.pumpAndSettle();
        await _reach(tester, _caption);
      }

      await mount(first.id);
      expect(
        tester.widget<TextField>(_caption).controller?.text,
        'First kitchen draft',
      );
      await mount(second.id);
      expect(
        tester.widget<TextField>(_caption).controller?.text,
        'Second kitchen draft',
      );
      store.change(uid: 'other', business: false);
      await tester.pumpAndSettle();
      expect(_caption, findsNothing);
      expect(store.attempted, isEmpty);
      await mount(null);
      expect(
        tester.widget<TextField>(_caption).controller?.text,
        'Other account draft',
      );
      store.change(uid: 'owner');
      await tester.pumpAndSettle();
      await _reach(tester, _caption);
      expect(
        tester.widget<TextField>(_caption).controller?.text,
        'Customer draft',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an older draft is assigned to a restaurant only after confirmation',
    (tester) async {
      const legacyKey = 'mediaDraft.owner';
      SharedPreferences.setMockInitialValues({
        legacyKey: _draft(null, 'Keep this older draft'),
      });
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      final recover = find.text(l.storyRecoverOlderDraft);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(_secondDraft), isNull);
      expect(find.text('Keep this older draft'), findsNothing);
      await tester.tap(recover);
      await tester.pumpAndSettle();
      expect(find.text(l.storyRecoverOlderDraftBody), findsOneWidget);
      await tester.tap(find.text(l.cancel));
      await tester.pumpAndSettle();
      expect(prefs.containsKey(legacyKey), isTrue);
      expect(prefs.getString(_secondDraft), isNull);
      await tester.tap(recover);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.storyRecoverDraft));
      await tester.pumpAndSettle();
      await _reach(tester, _caption);
      expect(
        tester.widget<TextField>(_caption).controller?.text,
        'Keep this older draft',
      );
      expect(prefs.containsKey(legacyKey), isFalse);
      final restored = jsonDecode(prefs.getString(_secondDraft)!);
      expect(restored['authorRestaurantId'], second.id);
      expect(restored['id'], isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'restaurant review is personal only and customer feedback stays on screen',
    (tester) async {
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        _app(
          store,
          RestaurantBusinessProfile(
            id: visited.id,
            repository: _Profiles(visited),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Lovely coffee'));
      expect(find.text('Write a review'), findsNothing);
      expect(find.text('Add Story'), findsNothing);
      store.change(business: false);
      await tester.pumpAndSettle();
      expect(find.text('Lovely coffee'), findsOneWidget);
      expect(find.text('Write a review'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the menu-item page keeps reviews visible but hides writing in business mode',
    (tester) async {
      final store = _Store(remotePosts: _communityPosts());
      addTearDown(store.dispose);
      await tester.pumpWidget(
        _app(store, MenuItemDetail(restaurantId: visited.id, itemId: 'coffee')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Great espresso'), findsOneWidget);
      final l = AppLocalizations.of(
        tester.element(find.byType(MenuItemDetail)),
      );
      expect(find.text(l.itemWriteReview), findsNothing);
      store.change(business: false);
      await tester.pumpAndSettle();
      expect(find.text('Great espresso'), findsOneWidget);
      expect(find.text(l.itemWriteReview), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'old business drafts discard competing tags while personal drafts retain their review shortcut',
    (tester) async {
      String tagged(String? author) => jsonEncode({
        ...jsonDecode(_draft(author, 'Espresso draft')) as Map<String, dynamic>,
        'businessRestaurantId': visited.id,
        'businessMenuItemId': 'coffee',
      });
      SharedPreferences.setMockInitialValues({
        _firstDraft: tagged(first.id),
        _personalDraft: tagged(null),
      });
      final store = _Store(
        remotePosts: FirestorePosts(firestore: _MenuFirestore()),
      );
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: first.id)));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      await _reach(tester, find.byKey(const ValueKey('composer-item')));
      expect(find.text('Espresso'), findsNothing);
      expect(find.text(l.storyTagProduct), findsOneWidget);
      expect(find.byKey(const ValueKey('composer-restaurant')), findsNothing);
      expect(find.text(l.itemWriteReview), findsNothing);
      await tester.pumpWidget(const SizedBox());
      store.change(business: false);
      await tester.pumpWidget(_app(store, _composer()));
      await tester.pumpAndSettle();
      await _reach(tester, find.text(l.itemWriteReview));
      expect(find.text(l.itemWriteReview), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a product removed during preview is cleared before submission', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      _secondDraft: jsonEncode({
        ...jsonDecode(_draft(second.id, 'Keep the promotion'))
            as Map<String, dynamic>,
        'businessMenuItemId': 'second-coffee',
        'menuItemRestaurantId': second.id,
      }),
    });
    final store = _Store();
    addTearDown(store.dispose);
    await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
    await tester.pumpAndSettle();
    await _reach(tester, find.text('Preview post'));
    await tester.tap(find.text('Preview post'));
    await tester.pumpAndSettle();
    store.memberships = [
      first,
      RestaurantProfileData(second.id, {...second.values, 'menuItems': []}),
    ];
    store.change(restaurant: second.id);
    await tester.pumpAndSettle();
    await _reach(
      tester,
      find.text('Publish story'),
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Publish story'));
    await tester.pumpAndSettle();
    expect(store.attempted, isEmpty);
    final saved = jsonDecode(
      (await SharedPreferences.getInstance()).getString(_secondDraft)!,
    ) as Map;
    expect(saved['caption'], 'Keep the promotion');
    expect(saved['authorRestaurantId'], second.id);
    expect(saved['businessMenuItemId'], isNull);
    await _reach(tester, find.text('Preview post'));
    await tester.tap(find.text('Preview post'));
    await tester.pumpAndSettle();
    await _reach(
      tester,
      find.text('Publish story'),
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Publish story'));
    await tester.pumpAndSettle();
    expect(store.attempted.single.businessMenuItemId, isNull);
    expect(store.attempted.single.authorRestaurantId, second.id);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a mismatched scoped draft is preserved and cannot be published',
    (tester) async {
      final original = _draft(first.id, 'Wrong restaurant draft');
      SharedPreferences.setMockInitialValues({_secondDraft: original});
      final store = _Store();
      addTearDown(store.dispose);
      await tester.pumpWidget(_app(store, _composer(restaurantId: second.id)));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.byType(CreateScreen)));
      expect(find.text(l.storyDraftIdentityMismatch), findsOneWidget);
      expect(find.text(l.previewPost), findsNothing);
      expect(store.attempted, isEmpty);
      await tester.pumpWidget(const SizedBox());
      expect(
        (await SharedPreferences.getInstance()).getString(_secondDraft),
        original,
      );
    },
  );

  for (final language in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'empty business menu and official location fit $language $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final store = _Store();
          addTearDown(store.dispose);
          store.memberships = [first, _place(second.id, second.name)];
          await tester.pumpWidget(
            _app(
              store,
              _composer(restaurantId: second.id),
              language: language,
              brightness: brightness,
            ),
          );
          await tester.pumpAndSettle();
          final composer = tester.element(find.byType(CreateScreen));
          final l = AppLocalizations.of(composer);
          expect(find.text(l.storyPostingAs(second.name)), findsOneWidget);
          expect(find.text(l.storyLocationMissing), findsOneWidget);
          final field = find.byKey(const ValueKey('composer-item'));
          await _reach(tester, field);
          expect(find.text(l.dirNoItems), findsOneWidget);
          expect(
            find.byKey(const ValueKey('composer-restaurant')),
            findsNothing,
          );
          expect(
            tester
                .widget<ListTile>(
                  find.descendant(of: field, matching: find.byType(ListTile)),
                )
                .onTap,
            isNull,
          );
          expect(
            Directionality.of(composer),
            language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
