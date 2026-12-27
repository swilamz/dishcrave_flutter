import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/menu_item_detail.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/public_profile.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/restaurant_profile_screen.dart';
import 'package:dishcrave_flutter/safety_report.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/threaded_comments.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _viewer = 'viewer';
const _otherManager = 'other-manager';
const _customer = 'customer';
const _first = 'first-restaurant';
const _second = 'second-restaurant';
const _unmanaged = 'third-restaurant';

Map<String, dynamic> _restaurant(String name, List<String> managers) => {
  'name': name,
  'verificationStatus': 'approved',
  'ownerUid': managers.first,
  'managerUids': managers,
  'menuItems': [
    {
      'id': 'espresso',
      'name': 'Espresso',
      'category': 'Coffee',
      'priceCents': 200,
    },
  ],
};

FoodPost _post(
  String id,
  String author, {
  String? business,
  String? taggedBusiness,
}) => FoodPost(
  id: id,
  author: author,
  authorName: author,
  authorRestaurantId: business,
  businessRestaurantId: taggedBusiness,
  caption: id,
  category: 'Coffee',
  media: 'assets/food/coffee.jpg',
  createdAt: DateTime.now(),
);

Map<String, dynamic> _comment(String uid, String text, {String? parent}) => {
  'uid': uid,
  'name': uid,
  'text': text,
  'parentId': parent,
};

Map<String, dynamic> _review(String uid, String text) => {
  'uid': uid,
  'name': uid,
  'text': text,
  'rating': 4,
  'itemId': 'espresso',
};

class _Firestore extends Fake implements FirebaseFirestore {
  final rootReads = <String>[];
  final records = <String, Map<String, dynamic>>{
    'restaurants/$_first': _restaurant('First Restaurant', [
      _viewer,
      _otherManager,
    ]),
    'restaurants/$_second': _restaurant('Second Restaurant', [
      _viewer,
      _otherManager,
    ]),
    'restaurants/$_unmanaged': _restaurant('Third Restaurant', [_customer]),
    for (final (id, name) in [
      (_first, 'First Restaurant'),
      (_second, 'Second Restaurant'),
      (_unmanaged, 'Third Restaurant'),
    ])
      'publicRestaurants/$id': {
        ..._restaurant(name, [_viewer])
          ..remove('ownerUid')
          ..remove('managerUids'),
        'claimable': false,
      },
  };
  final memberships =
      StreamController<QuerySnapshot<Map<String, dynamic>>>.broadcast();

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this, path);

  @override
  DocumentReference<Map<String, dynamic>> doc(String path) =>
      _Document(this, path);

  List<_Snapshot> rows(String path) => [
    for (final record in records.entries)
      if (record.key.startsWith('$path/') &&
          !record.key.substring(path.length + 1).contains('/'))
        _Snapshot(record.key, record.value),
  ];

  void syncMemberships({bool fromCache = false}) {
    memberships.add(
      _QuerySnapshot(
        rows('restaurants')
            .where(
              (row) => (row.data()['managerUids'] as List).contains(_viewer),
            )
            .toList(),
        fromCache: fromCache,
      ),
    );
  }
}

// ignore: subtype_of_sealed_class
class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.db, this.path, {this.membershipQuery = false});
  final _Firestore db;
  @override
  final String path;
  final bool membershipQuery;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      db.doc('${this.path}/$path');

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
  }) => arrayContains == null
      ? this
      : _Collection(db, path, membershipQuery: true);

  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) => this;

  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => _QuerySnapshot(db.rows(path));

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => membershipQuery
      ? db.memberships.stream
      : Stream.value(_QuerySnapshot(db.rows(path)));
}

// ignore: subtype_of_sealed_class
class _Document extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _Document(this.db, this.path);
  final _Firestore db;
  @override
  final String path;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      db.collection('${this.path}/$path');

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    db.rootReads.add(path);
    return Stream.value(_Snapshot(path, db.records[path]));
  }
}

// ignore: subtype_of_sealed_class
class _Snapshot extends Fake
    implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _Snapshot(this.path, this.fields);
  final String path;
  final Map<String, dynamic>? fields;

  @override
  String get id => path.split('/').last;
  @override
  bool get exists => fields != null;
  @override
  SnapshotMetadata get metadata => _Metadata(false);
  @override
  Map<String, dynamic> data() => fields ?? {};
}

class _QuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  _QuerySnapshot(this.docs, {bool fromCache = false})
    : metadata = _Metadata(fromCache);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  @override
  final SnapshotMetadata metadata;
}

class _Metadata extends Fake implements SnapshotMetadata {
  _Metadata(this.isFromCache);
  @override
  final bool isFromCache;
  @override
  bool get hasPendingWrites => false;
}

class _Fixture {
  _Fixture({Future<String?> Function()? token}) {
    store = SocialStore(
      remotePosts: FirestorePosts(
        firestore: db,
        media: LocalMediaClient(
          baseUrl: 'https://media.example.test',
          userId: () => store.profileUserId,
          token: token ?? () async => 'fixture-token',
          streamClient: () => MockClient((request) async {
            final query = jsonDecode(request.body);
            final kind = query['kind'], parent = query['parent'];
            final path = kind == 'comments'
                ? 'posts/$parent/comments'
                : 'restaurants/$parent/$kind';
            final docs = [
              for (final row in db.rows(path))
                {'id': row.id, 'data': row.data()},
            ];
            return http.Response(
              '${jsonEncode({'docs': docs}, toEncodable: (v) => v is Timestamp ? [v.seconds, v.nanoseconds] : throw StateError('Invalid data'))}\n',
              200,
              headers: {'content-type': 'application/x-ndjson; charset=utf-8'},
            );
          }),
          client: MockClient((request) async {
            if (request.method == 'GET' &&
                request.url.path.startsWith('/v1/profiles/')) {
              return http.Response(
                jsonEncode({
                  'name': request.url.pathSegments.last,
                  'handle': 'fixture.profile',
                  'bio': 'Fixture biography',
                }),
                200,
              );
            }
            if (request.url.path == '/v1/posts/my-post/comments/own-comment') {
              changes.add(request);
              if (failChange) return http.Response('{}', 503);
              return request.method == 'DELETE'
                  ? http.Response('', 204)
                  : http.Response('{}', 200);
            }
            if (request.url.path == '/v1/safety/reports') {
              submittedReports.add(request);
              return http.Response('{"received":true}', 200);
            }
            throw StateError(
              'Unexpected request: ${request.method} ${request.url.path}',
            );
          }),
        ),
      ),
    )..profileUserId = _viewer;
    addTearDown(() async {
      store.dispose();
      await db.memberships.close();
    });
  }

  final db = _Firestore();
  final changes = <http.Request>[];
  bool failChange = false;
  final submittedReports = <http.Request>[];
  late final SocialStore store;

  Future<void> mount(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> mountPost(
    WidgetTester tester,
    FoodPost post, {
    bool detail = false,
  }) => mount(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: PostCard(post, detail: detail, engagementActive: false),
      ),
    ),
  );

  Future<void> mountRestaurant(WidgetTester tester, String id) => mount(
    tester,
    RestaurantProfileScreen(
      key: ValueKey(id),
      id: id,
      repository: FirestoreRestaurantProfileRepository(
        db: db,
        media: store.remotePosts!.media,
      ),
      avatarBuilder: (_, name) =>
          CircleAvatar(child: Text(name.characters.first)),
      onEdit: (_) async {},
      onDashboard: (_) async {},
      onManageMedia: (_) async {},
      onReview: (_) async {},
      onFollowers: (_) async {},
    ),
  );
}

Finder _reportTarget(ReportType type, String id) => find.byWidgetPredicate(
  (widget) =>
      widget is SafetyReportMenu &&
      widget.target.type == type &&
      widget.target.id == id,
);

Finder _reportButton(ReportType type, String id) => find.descendant(
  of: _reportTarget(type, id),
  matching: find.byTooltip('More actions'),
);

Future<void> _openReport(
  WidgetTester tester,
  ReportType type,
  String id,
  String sheetTitle,
) async {
  final menu = _reportButton(type, id);
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Report'));
  await tester.pumpAndSettle();
  expect(find.text(sheetTitle), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  test(
    'ordinary restaurant profile reads never fall back to canonical roots',
    () async {
      final fixture = _Fixture();
      final repository = FirestoreRestaurantProfileRepository(
        db: fixture.db,
        media: fixture.store.remotePosts!.media,
      );
      final projected = await repository.restaurant(_first).first;
      expect(projected?.name, 'First Restaurant');
      expect(projected?.values.containsKey('managerUids'), isFalse);
      fixture.db.records.remove('publicRestaurants/$_first');
      expect(await repository.restaurant(_first).first, isNull);
      expect(fixture.db.rootReads, [
        'publicRestaurants/$_first',
        'publicRestaurants/$_first',
      ]);
      expect(fixture.db.records['restaurants/$_first'], isNotNull);
    },
  );

  testWidgets(
    'detached business posts remain reportable until membership is unknown or granted',
    (tester) async {
      final token = Completer<String?>();
      final tokenRequested = Completer<void>();
      final fixture = _Fixture(
        token: () {
          tokenRequested.complete();
          return token.future;
        },
      );
      fixture.store.connectBusinessContext();
      await fixture.mountPost(
        tester,
        _post('detached-post', '', business: _unmanaged),
      );
      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      await _openReport(
        tester,
        ReportType.post,
        'detached-post',
        'Report post',
      );

      final send = find.widgetWithText(FilledButton, 'Send report');
      final privacy = find.text('Privacy violation');
      await tester.ensureVisible(privacy);
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
      fixture.db.syncMemberships(fromCache: true);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('verify your restaurant permissions'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(send).onPressed, isNull);

      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pump();
      expect(tokenRequested.isCompleted, isTrue);
      fixture.db.records['restaurants/$_unmanaged'] = _restaurant(
        'Third Restaurant',
        [_customer, _viewer],
      );
      fixture.db.syncMemberships();
      await tester.pump();
      token.complete('fixture-token');
      await tester.pumpAndSettle();
      expect(fixture.submittedReports, isEmpty);
      expect(
        find.text("You can't report your own account or content."),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
    },
  );

  testWidgets(
    'own profile has no Report or Block; another profile keeps both',
    (tester) async {
      final fixture = _Fixture();
      await fixture.mount(
        tester,
        const PublicUserProfile(_viewer, key: ValueKey(_viewer)),
      );
      expect(find.text('Fixture biography'), findsOneWidget);
      expect(find.byTooltip('More actions'), findsNothing);
      await fixture.mount(
        tester,
        const PublicUserProfile(_customer, key: ValueKey(_customer)),
      );
      final menu = _reportButton(ReportType.profile, _customer);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Report'), findsOneWidget);
      expect(find.text('Block account'), findsOneWidget);
    },
  );

  testWidgets('own post overflow retains Edit and Delete without Report', (
    tester,
  ) async {
    final fixture = _Fixture();
    await fixture.mountPost(tester, _post('personal-post', _viewer));
    await tester.tap(find.byTooltip('Post options'));
    await tester.pumpAndSettle();
    expect(find.text('Edit post'), findsOneWidget);
    expect(find.text('Delete post'), findsOneWidget);
    expect(find.text('Report'), findsNothing);
  });

  testWidgets(
    'all managed business identities suppress reporting while membership is current',
    (tester) async {
      final fixture = _Fixture();
      fixture.store.connectBusinessContext();
      await fixture.mountPost(
        tester,
        _post('second-story', _otherManager, business: _second),
        detail: true,
      );
      expect(_reportButton(ReportType.post, 'second-story'), findsNothing);
      fixture.db.syncMemberships(fromCache: true);
      await tester.pumpAndSettle();
      expect(_reportButton(ReportType.post, 'second-story'), findsNothing);
      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      fixture.store.selectBusiness(_first);
      await tester.pumpAndSettle();
      expect(_reportButton(ReportType.post, 'second-story'), findsNothing);
      fixture.store.selectBusiness(_second);
      await tester.pumpAndSettle();
      expect(_reportButton(ReportType.post, 'second-story'), findsNothing);
      fixture.db.records['restaurants/$_second'] = _restaurant(
        'Second Restaurant',
        [_otherManager],
      );
      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      await _openReport(tester, ReportType.post, 'second-story', 'Report post');
    },
  );

  testWidgets(
    'uploader cannot report former brand post but can report a manager’s personal story',
    (tester) async {
      final fixture = _Fixture();
      fixture.store.connectBusinessContext();
      await fixture.mountPost(
        tester,
        _post('old-brand-post', _viewer, business: _unmanaged),
      );
      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      expect(_reportButton(ReportType.post, 'old-brand-post'), findsNothing);
      await fixture.mountPost(
        tester,
        _post('tagged-customer-post', _otherManager, taggedBusiness: _first),
      );
      await _openReport(
        tester,
        ReportType.post,
        'tagged-customer-post',
        'Report post',
      );
    },
  );

  testWidgets(
    'managed restaurant hides Report and keeps Edit while customer feedback remains reportable',
    (tester) async {
      final fixture = _Fixture();
      fixture.db.records['restaurants/$_first/reviews/own-review'] = _review(
        _viewer,
        'My feedback',
      );
      fixture.db.records['restaurants/$_first/reviews/customer-review'] =
          _review(_customer, 'Customer feedback to moderate');
      fixture.store.connectBusinessContext();
      await fixture.mountRestaurant(tester, _first);
      fixture.db.syncMemberships();
      await tester.pumpAndSettle();
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Add Story'), findsOneWidget);
      expect(_reportButton(ReportType.restaurant, _first), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Customer feedback to moderate'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('My feedback'), findsOneWidget);
      expect(
        _reportButton(ReportType.restaurantReview, 'own-review'),
        findsNothing,
      );
      await _openReport(
        tester,
        ReportType.restaurantReview,
        'customer-review',
        'Report review',
      );
    },
  );

  testWidgets('unmanaged restaurant still makes its Report action available', (
    tester,
  ) async {
    final fixture = _Fixture();
    fixture.store.connectBusinessContext();
    await fixture.mountRestaurant(tester, _unmanaged);
    fixture.db.syncMemberships();
    await tester.pumpAndSettle();
    await _openReport(
      tester,
      ReportType.restaurant,
      _unmanaged,
      'Report restaurant',
    );
  });

  testWidgets(
    'authors can edit immediately for ten minutes and always delete',
    (tester) async {
      final fixture = _Fixture();
      fixture.db.records['posts/my-post/comments/own-comment'] = {
        ..._comment(_viewer, 'Original'),
        'createdAt': Timestamp.now(),
      };
      fixture.db.records['posts/my-post/comments/customer-reply'] = _comment(
        _customer,
        'Other',
        parent: 'own-comment',
      );
      await fixture.mount(
        tester,
        Scaffold(body: ThreadedComments(_post('my-post', _viewer))),
      );
      final menu = find.byTooltip('Comment options');
      expect(menu, findsOneWidget);
      Future<void> select(String label) async {
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await select('Edit comment');
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, 'Original');
      await tester.enterText(field, '  ');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save changes'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(field, 'Changed');
      await tester.pump();
      fixture.failChange = true;
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'Changed');
      fixture.failChange = false;
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(fixture.changes.last.method, 'PATCH');
      expect(jsonDecode(fixture.changes.last.body), {'text': 'Changed'});
      await tester.pump(const Duration(minutes: 10, seconds: 1));
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Edit comment'), findsNothing);
      await tester.tap(find.text('Delete comment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fixture.changes.length, 2);
      await select('Delete comment');
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(fixture.changes.length, 3);
      expect(fixture.changes.last.method, 'DELETE');
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'post owner can report a customer reply but their own comment is excluded',
    (tester) async {
      final fixture = _Fixture();
      fixture.db.records['posts/my-post/comments/own-comment'] = _comment(
        _viewer,
        'My comment',
      );
      fixture.db.records['posts/my-post/comments/customer-reply'] = _comment(
        _customer,
        'Customer reply',
        parent: 'own-comment',
      );
      await fixture.mount(
        tester,
        Scaffold(body: ThreadedComments(_post('my-post', _viewer))),
      );
      expect(find.text('My comment'), findsOneWidget);
      expect(find.text('Reply'), findsNWidgets(2));
      expect(_reportButton(ReportType.comment, 'own-comment'), findsNothing);
      await _openReport(
        tester,
        ReportType.comment,
        'customer-reply',
        'Report comment',
      );
    },
  );

  testWidgets(
    'menu item reviews hide self-report and allow reporting a customer review',
    (tester) async {
      final fixture = _Fixture();
      fixture.db.records['restaurants/$_first/menuItemReviews/own-review'] =
          _review(_viewer, 'My item review');
      fixture
              .db
              .records['restaurants/$_first/menuItemReviews/customer-review'] =
          _review(_customer, 'Another diner’s item review');
      await fixture.mount(
        tester,
        const MenuItemDetail(restaurantId: _first, itemId: 'espresso'),
      );
      expect(find.text('My item review'), findsOneWidget);
      expect(_reportButton(ReportType.itemReview, 'own-review'), findsNothing);
      await _openReport(
        tester,
        ReportType.itemReview,
        'customer-review',
        'Report review',
      );
    },
  );
}
