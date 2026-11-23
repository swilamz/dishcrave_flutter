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
