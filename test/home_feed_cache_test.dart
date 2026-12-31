import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/home_feed_cache.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Db extends Fake implements FirebaseFirestore {}

class _Source extends Fake implements FeedSource {
  var result = Completer<List<FeedEntry>>();
  int calls = 0;
  @override
  Future<List<FeedEntry>> fetch(
    FeedDirection direction,
    FeedCursor? boundary,
    int limit, {
    bool cached = false,
  }) async {
    calls++;
    return result.future;
  }

  @override
  Stream<bool> watchNewer(FeedCursor? head) => const Stream.empty();
}

class _Posts extends FirestorePosts {
  _Posts(this.homeFeed)
    : super(
        firestore: _Db(),
        media: LocalMediaClient(
          baseUrl: 'https://media.test',
          userId: () => 'a',
        ),
      );
  @override
  final _Source homeFeed;
}

FeedEntry entry(int n) => (
  cursor: FeedCursor(n, 987, 'p$n'),
  post: FoodPost(
    id: 'p$n',
    author: 'author$n',
    caption: 'post $n',
    media: 'local-media:m$n',
    category: 'Coffee',
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late HomeFeedCache cache;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cache = HomeFeedCache(prefs, 'a', 'https://media.test');
  });

  Future<SocialStore> open(_Source source) async {
    final store = SocialStore(remotePosts: _Posts(source));
    addTearDown(store.dispose);
    await store.load();
    store.profileUserId = 'a';
    store.connectFeed();
    return store;
  }

  test('bounded by viewer, server, age and valid data', () {
    cache.save(List.generate(30, entry), confirmed: true);
    expect(cache.read(), hasLength(12));
    expect(cache.read().first.cursor.nanoseconds, 987);
    expect(HomeFeedCache(prefs, 'b', cache.origin).read(), isEmpty);
    final key = HomeFeedCache.key('a');
    final raw = prefs.getString(key)!;
    expect(HomeFeedCache(prefs, 'a', 'other').read(), isEmpty);
    final expired = jsonDecode(raw)..['time'] = 0;
    prefs.setString(key, jsonEncode(expired));
    expect(cache.read(), isEmpty);
    prefs.setString(key, '{');
    expect(cache.read(), isEmpty);
  });

  test('warm launch shows last page immediately and keeps new arrivals behind hint', () async {
    final first = _Source()..result.complete([entry(2), entry(1)]);
    final store = await open(first);
    await store.refreshFeed();
    final next = _Source();
    final reopened = await open(next);
    final timeline = reopened.homeTimeline!;
    expect(timeline.posts.first.id, 'p2');
    expect(timeline.loadingInitial, false);
    expect(timeline.leadingEntries(12), isEmpty);
    expect(timeline.hasOlder, false);
    reopened.connectFeed();
    next.result.complete([entry(3), entry(2), entry(1)]);
    await reopened.refreshFeed();
    expect(next.calls, 1);
    expect(timeline.posts.first.id, 'p2');
    expect(timeline.newPostsAvailable, true);
    await reopened.refreshFeed();
    expect(timeline.posts.first.id, 'p3');
    expect(timeline.newPostsAvailable, false);
    timeline.updatePost('p3', null);
    timeline.setBlockedAuthors({'author2'});
    expect(cache.read().map((e) => e.post.id), ['p1']);
    reopened.clearAccount();
    expect(cache.read(), isEmpty);
  });

  test(
    'transient failures preserve preview, denied access removes it',
    () async {
      cache.save([entry(1)], confirmed: true);
      final source = _Source();
      final store = await open(source);
      source.result.completeError(const MediaFailure('busy', statusCode: 503));
      await store.refreshFeed();
      expect(store.homeTimeline!.posts.single.id, 'p1');
      source.result = Completer();
      final retry = store.refreshFeed();
      source.result.completeError(
        const MediaFailure('denied', statusCode: 403),
      );
      await retry;
      expect(store.homeTimeline!.posts, isEmpty);
      expect(cache.read(), isEmpty);
    },
  );

  test('an empty server page removes the entire preview on disk', () async {
    cache.save([entry(2), entry(1)], confirmed: true);
    final source = _Source();
    final store = await open(source);
    expect(store.homeTimeline!.posts, hasLength(2));
    source.result.complete([]);
    await store.refreshFeed();
    expect(store.homeTimeline!.posts, isEmpty);
    expect(cache.read(), isEmpty);
  });

  test('a response after logout cannot refill the cache', () async {
    cache.save([entry(1)], confirmed: true);
    final source = _Source();
    final store = await open(source);
    final pending = store.refreshFeed();
    store.clearAccount();
    source.result.complete([entry(2)]);
    await pending;
    expect(store.homeTimeline!.posts, isEmpty);
    expect(cache.read(), isEmpty);
  });
}
