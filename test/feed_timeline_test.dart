import 'dart:async';

import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter_test/flutter_test.dart';

FeedEntry _entry(
  int number, {
  int? seconds,
  int nanos = 0,
  int revision = 0,
  String author = 'critic',
  String? restaurant,
}) {
  final id = number.toString().padLeft(5, '0');
  return (
    cursor: FeedCursor(seconds ?? number, nanos, id),
    post: FoodPost(
      id: id,
      author: author,
      authorRestaurantId: restaurant,
      caption: 'Post $number',
      category: 'Coffee',
      media: 'assets/food/coffee.jpg',
      revision: revision,
    ),
  );
}

class _Source implements FeedSource {
  _Source(this.rows);

  final List<FeedEntry> rows;
  var calls = 0, readRows = 0, requestedRows = 0, headStarts = 0;
  final events = StreamController<bool>.broadcast();
  final boundaries = <(FeedDirection, String?)>[];
  Object? error;
  Completer<void>? delay;
  bool holdSnapshot = false;

  @override
  Future<List<FeedEntry>> fetch(
    FeedDirection direction,
    FeedCursor? boundary,
    int limit, {
    bool cached = false,
  }) async {
    calls++;
    requestedRows += limit;
    boundaries.add((direction, boundary?.id));
    final snapshot = holdSnapshot ? [...rows] : rows;
    await delay?.future;
    if (!cached && error != null) throw error!;
    final older = direction == FeedDirection.older;
    final candidates =
        snapshot.where((row) {
          if (boundary == null) return true;
          final order = row.cursor.compareTo(boundary);
          return older ? order < 0 : order > 0;
        }).toList()..sort(
          (left, right) => older
              ? right.cursor.compareTo(left.cursor)
              : left.cursor.compareTo(right.cursor),
        );
    final result = candidates.take(limit).toList();
    readRows += result.length;
    return result;
  }

  @override
  Stream<bool> watchNewer(FeedCursor? head) {
    headStarts++;
    return events.stream;
  }
}

Iterable<String> _ids(FeedTimeline timeline) => timeline.posts.map((p) => p.id);

void main() {
  FeedTimeline timeline({int pageSize = 3, int capacity = 192}) {
    final t = FeedTimeline(
      name: 'test',
      pageSize: pageSize,
      capacity: capacity,
    );
    addTearDown(t.dispose);
    return t;
  }

  _Source source(List<FeedEntry> entries) {
    final s = _Source(entries);
    addTearDown(s.events.close);
    return s;
  }

  test(
    'personal blocks leave page cursors, brand posts and account reset intact',
    () async {
      final t = timeline(pageSize: 2);
      final s = source([
        _entry(6, author: 'blocked'),
        _entry(5, author: 'blocked'),
        _entry(4, author: 'blocked', restaurant: 'cafe'),
        _entry(3, author: 'other'),
        _entry(2, author: 'blocked'),
      ]);
      t.setBlockedAuthors({'blocked'});
      await t.setSources([s]);
      expect(t.posts, isEmpty);
      expect(t.hasHiddenPosts, isTrue);
      expect(t.hasOlder, isTrue);
      expect(t.leadingEntries(2).map((e) => e.post.id), ['00006', '00005']);
      await t.loadOlder();
      // The pager refills after its buffered lookahead, even when the visible
      // page has no cards.
      expect(s.boundaries[1], (FeedDirection.older, '00004'));
      expect(_ids(t), ['00004', '00003']);
      t.setBlockedAuthors({});
      expect(_ids(t), ['00006', '00005', '00004', '00003']);
      t.setBlockedAuthors({'blocked'});
      t.clear();
      await t.setSources([s]);
      expect(_ids(t), ['00006', '00005']);
    },
  );

  test(
    'empty, short, and exactly one-page feeds end from the first query',
    () async {
      for (final length in [0, 2, 3]) {
        final s = source(List.generate(length, _entry));
        final t = timeline();
        await t.setSources([s]);
        expect(t.posts.length, length);
        expect(t.hasOlder, false);
        expect(t.loadingInitial, false);
        await t.loadOlder();
        expect(s.calls, 1);
        expect(s.requestedRows, 4);
      }
    },
  );

  test(
    'nanoseconds and document IDs order pages at identical timestamps',
    () async {
      final s = source([
        for (var id = 1; id <= 7; id++) _entry(id, seconds: 1),
        _entry(0, seconds: 1, nanos: 1),
      ]);
      final t = timeline();
      await t.setSources([s]);
      expect(_ids(t), ['00000', '00007', '00006']);
      await t.loadOlder();
      expect(s.boundaries[1], (FeedDirection.older, '00005'));
      await t.loadOlder();
      expect(_ids(t), [
        '00000',
        for (var id = 7; id >= 1; id--) _entry(id).post.id,
      ]);
      expect(t.hasOlder, false);
      expect(s.readRows, 8);
    },
  );

  test(
    'Following merges dense and sparse sources with independent cursors',
    () async {
      final dense = source([for (var i = 7; i <= 25; i++) _entry(i)]);
      final sparse = source([_entry(26), _entry(7), _entry(4), _entry(2)]);
      final tag = source([_entry(26), _entry(10), _entry(1)]);
      final t = timeline();
      await t.setSources([dense, sparse, tag]);
      expect(_ids(t), ['00026', '00025', '00024']);
      while (t.hasOlder) {
        await t.loadOlder();
      }
      expect(_ids(t), [
        for (var i = 26; i >= 7; i--) _entry(i).post.id,
        '00004',
        '00002',
        '00001',
      ]);
      expect(dense.boundaries.any((b) => b.$2 == '00023'), true);
      expect(sparse.boundaries[1], (FeedDirection.older, '00004'));
      expect(_ids(t).toSet().length, t.posts.length);
    },
  );

  test(
    'simultaneous triggers share the request and failed pages retry in place',
    () async {
      final s = source([for (var i = 1; i <= 9; i++) _entry(i)]);
      final t = timeline();
      await t.setSources([s]);
      final initial = t.posts;
      s.delay = Completer<void>();
      s.error = StateError('page failed');
      final first = t.loadOlder(), second = t.loadOlder();
      expect(identical(first, second), true);
      expect(t.loadingOlder, true);
      s.delay!.complete();
      await first;
      expect(t.posts, same(initial));
      expect(t.olderError, same(s.error));
      final failureCursor = s.boundaries.last;
      s.error = null;
      await t.loadOlder();
      expect(s.boundaries.last, failureCursor);
      expect(_ids(t), ['00009', '00008', '00007', '00006', '00005', '00004']);
      expect(t.olderError, null);
    },
  );

  test('refresh and sign-out discard old requests while the live head remains stable', () async {
    final s = source([for (var i = 1; i <= 14; i++) _entry(i)]);
    final t = timeline();
    await t.setSources([s]);
    final initial = t.posts;
    s.rows.add(_entry(15));
    s.events.add(true);
    await Future<void>.delayed(Duration.zero);
    expect(t.newPostsAvailable, true);
    expect(t.posts, same(initial));
    s.delay = Completer<void>();
    final older = t.loadOlder(), refresh = t.refresh();
    expect(identical(t.refresh(), refresh), true);
    s.delay!.complete();
    await Future.wait([older, refresh]);
    expect(_ids(t), ['00015', '00014', '00013']);
    expect(t.newPostsAvailable, false);
    expect(s.boundaries.last.$2, null);
    s.delay = Completer<void>();
    final oldAccount = t.loadOlder();
    t.clear();
    final next = source([_entry(99)]);
    await t.setSources([next]);
    s.delay!.complete();
    await oldAccount;
    expect(_ids(t), ['00099']);
    expect(s.events.hasListener, false);
  });

  test('changing followed groups removes unfollowed cards before a delayed request', () async {
    final a = source([_entry(5), _entry(3), _entry(1)]);
    final b = source([_entry(4), _entry(2)]);
    final t = timeline();
    await t.setSources([a, b]);
    b.delay = Completer<void>();
    final oldScope = t.loadOlder();
    final updated = t.setSources([a], keep: (post) => post.id != '00004');
    expect(_ids(t), ['00005', '00003']);
    b.delay!.complete();
    await Future.wait([oldScope, updated]);
    expect(_ids(t), ['00005', '00003', '00001']);
  });

  test('only viewport posts receive edit and delete listeners', () async {
    final first = StreamController<FoodPost?>.broadcast();
    final second = StreamController<FoodPost?>.broadcast();
    final watches = {'00002': first, '00001': second};
    addTearDown(first.close);
    addTearDown(second.close);
    final t = FeedTimeline(
      name: 'visible',
      watchPost: (id) => watches[id]!.stream,
    );
    addTearDown(t.dispose);
    await t.setSources([
      source([_entry(2), _entry(1)]),
    ]);
    t.observePosts({'00002'});
    expect(first.hasListener, true);
    expect(second.hasListener, false);
    first.add(_entry(2, revision: 2).post);
    await Future<void>.delayed(Duration.zero);
    expect(t.posts.first.revision, 2);
    first.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(_ids(t), ['00001']);
    t.observePosts({});
    expect(first.hasListener, false);
  });

  test(
    'a delayed refresh cannot overwrite an edit or resurrect a deletion',
    () async {
      final first = StreamController<FoodPost?>.broadcast();
      final second = StreamController<FoodPost?>.broadcast();
      addTearDown(first.close);
      addTearDown(second.close);
      final watches = {'00003': first, '00002': second};
      final s = source([_entry(3), _entry(2), _entry(1)]);
      final t = FeedTimeline(
        name: 'refresh-race',
        watchPost: (id) => watches[id]!.stream,
      );
      addTearDown(t.dispose);
      await t.setSources([s]);
      t.observePosts(watches.keys.toSet());
      s
        ..holdSnapshot = true
        ..delay = Completer<void>();
      final refresh = t.refresh();
      first.add(_entry(3, revision: 2).post);
      second.add(null);
      await Future<void>.delayed(Duration.zero);
      s.delay!.complete();
      await refresh;
      expect(_ids(t), ['00003', '00001']);
      expect(t.posts.first.revision, 2);
    },
  );

  test(
    'cached first page has no authoritative cursor until reconnection',
    () async {
      final s = source([for (var i = 1; i <= 16; i++) _entry(i)]);
      final t = FeedTimeline(
        name: 'offline',
        pageSize: 3,
        connectionError: (error) => error is TimeoutException,
      );
      addTearDown(t.dispose);
      s.error = TimeoutException('Offline');
      await t.setSources([s]);
      expect(t.posts.length, 3);
      expect(t.offline, true);
      expect(t.hasOlder, false);
      expect(t.leadingEntries(4), isEmpty);
      s.error = null;
      await t.refresh();
      expect(t.offline, false);
      expect(t.hasOlder, true);
      await t.loadOlder();
      expect(_ids(t), ['00016', '00015', '00014', '00013', '00012', '00011']);
    },
  );

  test('5,000 posts page in both directions within the resident cap', () async {
    final s = source(List.generate(5000, _entry));
    final t = timeline(pageSize: 12, capacity: 192);
    final drawnIds = <String>{};
    await t.setSources([s]);
    while (true) {
      drawnIds.addAll(_ids(t));
      expect(t.posts.length, lessThanOrEqualTo(192));
      if (!t.hasOlder) break;
      await t.loadOlder();
    }
    expect(drawnIds.length, 5000);
    expect(s.readRows, 5000);
    expect(t.posts.last.id, '00000');
    expect(t.hasNewer, true);
    final olderQueries = s.calls;
    for (var i = 0; i < 10; i++) {
      await t.loadNewer();
      expect(t.posts.length, 192);
    }
    expect(t.posts.last.id, '00120');
    expect(s.calls - olderQueries, lessThanOrEqualTo(10));
    await t.loadOlder();
    expect(t.posts.last.id, '00108');
  });

  test(
    'large sparse Following scopes bound work per source and live listeners',
    () async {
      final sources = [
        for (var i = 0; i < 110; i++) source(i.isEven ? [_entry(i)] : []),
      ];
      final t = timeline(pageSize: 12);
      await t.setSources(sources);
      expect(t.posts.length, 12);
      expect(t.posts.first.id, '00108');
      expect(sources.fold(0, (count, s) => count + s.calls), 110);
      expect(sources.fold(0, (count, s) => count + s.headStarts), 8);
      while (t.hasOlder) {
        await t.loadOlder();
      }
      expect(t.posts.length, 55);
      expect(sources.fold(0, (count, s) => count + s.calls), 110);
    },
  );
}
