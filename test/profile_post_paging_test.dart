import 'dart:async';

import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile_post_grid.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Profiles extends Fake implements FirestorePosts {
  final requests =
      <
        ({
          String uid,
          bool saved,
          FeedCursor? boundary,
          Completer<PostGridPage> result,
        })
      >[];

  @override
  Future<PostGridPage> profilePage(
    String uid, {
    required bool saved,
    FeedCursor? boundary,
    FeedDirection direction = FeedDirection.older,
  }) {
    final result = Completer<PostGridPage>();
    requests.add((uid: uid, saved: saved, boundary: boundary, result: result));
    return result.future;
  }
}

PostGridPage _page(String id, {bool hasMore = false}) => (
  posts: [
    FoodPost(
      id: id,
      author: 'author',
      media: 'assets/food/coffee.jpg',
      caption: 'A post',
      category: 'Coffee',
    ),
  ],
  first: FeedCursor(42, 0, id),
  last: FeedCursor(42, 0, id),
  hasMore: hasMore,
);

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  test(
    'personal pages span business posts, including across a deleted cursor',
    () async {
      final rows = <ProfilePostRow>[
        for (var n = 1; n <= 137; n++)
          (
            cursor: FeedCursor(n ~/ 2, 0, n.toString().padLeft(3, '0')),
            personalPost: n > 71 || n % 3 == 0
                ? null
                : _page(n.toString()).posts.single,
          ),
      ];
      Future<PostGridPage> page(
        FeedDirection direction, [
        FeedCursor? boundary,
      ]) => readPersonalProfilePage(
        direction: direction,
        boundary: boundary,
        read: (after, count) async {
          final descending = direction == FeedDirection.older;
          return (descending ? rows.reversed : rows)
              .where(
                (row) =>
                    after == null ||
                    (descending
                        ? row.cursor.compareTo(after) < 0
                        : row.cursor.compareTo(after) > 0),
              )
              .take(count)
              .toList();
        },
      );

      final first = await page(FeedDirection.older);
      expect(first.posts, hasLength(24));
      expect(first.posts.first.id, '71');
      expect(first.hasMore, isTrue);
      expect(
        rows.singleWhere((row) => row.cursor == first.last).personalPost,
        isNull,
      );
      rows.removeWhere((row) => row.cursor == first.last);
      final second = await page(FeedDirection.older, first.last);
      expect(second.posts, hasLength(24));
      expect(second.hasMore, isFalse);
      expect(second.posts.last.id, '1');
      expect(
        second.posts
            .map((post) => post.id)
            .toSet()
            .intersection(first.posts.map((post) => post.id).toSet()),
        isEmpty,
      );
      final back = await page(FeedDirection.newer, second.first);
      expect(
        back.posts.map((post) => post.id),
        first.posts.map((post) => post.id),
      );
    },
  );

  test(
    'a batch cap gives an advancing cursor through business-only rows',
    () async {
      final cursors = <FeedCursor?>[];
      final page = await readPersonalProfilePage(
        direction: FeedDirection.older,
        read: (after, count) async {
          cursors.add(after);
          final next = after?.seconds ?? 400;
          return [
            for (var i = 1; i <= count; i++)
              (cursor: FeedCursor(next - i, 0, 'business'), personalPost: null),
          ];
        },
      );
      expect(cursors, hasLength(6));
      expect(cursors.last?.seconds, 240);
      expect(page.posts, isEmpty);
      expect(page.hasMore, isTrue);
      expect(page.last?.seconds, 208);
    },
  );

  testWidgets('bookmarks page and retry independently of Home', (tester) async {
    final profiles = _Profiles();
    final key = GlobalKey<ProfilePostGridState>();
    await tester.pumpWidget(
      _host(
        ProfilePostGrid(
          key: key,
          repository: profiles,
          uid: 'owner',
          saved: true,
        ),
      ),
    );
    expect(profiles.requests.single.saved, true);
    profiles.requests.last.result.complete(_page('latest', hasMore: true));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(ProfilePostGrid)));
    await tester.tap(find.text(l.bizLoadMore));
    expect(profiles.requests.last.boundary?.id, 'latest');
    profiles.requests.last.result.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-latest')), findsOneWidget);
    await tester.tap(find.text(l.retry));
    expect(profiles.requests.last.boundary?.id, 'latest');
    profiles.requests.last.result.complete(_page('older'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-older')), findsOneWidget);
    final refresh = key.currentState!.refresh();
    expect(profiles.requests.last.boundary?.id, 'latest');
    profiles.requests.last.result.complete(_page('newer-edit'));
    await refresh;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-newer-edit')), findsOneWidget);
  });

  testWidgets('a prior viewer cannot repopulate the current bookmarks', (
    tester,
  ) async {
    final profiles = _Profiles();
    Widget forUser(String uid) =>
        _host(ProfilePostGrid(repository: profiles, uid: uid, saved: true));
    await tester.pumpWidget(forUser('first'));
    await tester.pumpWidget(forUser('second'));
    expect(profiles.requests.map((request) => request.uid), [
      'first',
      'second',
    ]);
    profiles.requests.last.result.complete(_page('second-saved'));
    profiles.requests.first.result.complete(_page('first-saved'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grid-first-saved')), findsNothing);
    expect(find.byKey(const ValueKey('grid-second-saved')), findsOneWidget);
  });
}
