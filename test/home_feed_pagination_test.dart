import 'dart:async';

import 'package:dishcrave_flutter/feed_timeline.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FoodPost _post(String id) => FoodPost(
  id: id,
  author: 'maya',
  caption: 'Story $id',
  category: 'Coffee',
  media: 'assets/food/coffee.jpg',
);

List<FoodPost> _posts(String prefix, int count) => [
  for (var i = 0; i < count; i++) _post('$prefix-$i'),
];

class _Timeline extends FeedTimeline {
  _Timeline(this.rows) : super(name: 'test') {
    loadingInitial = false;
  }

  List<FoodPost> rows;
  bool more = false, headHint = false;
  int observations = 0;
  int olderLoads = 0, refreshes = 0, postReads = 0;
  Set<String> observed = {};
  Completer<void>? _page;
  List<FoodPost>? refreshedRows;

  @override
  List<FoodPost> get posts {
    postReads++;
    return rows;
  }

  @override
  bool get hasOlder => more;

  @override
  bool get newPostsAvailable => headHint;

  @override
  void observePosts(Set<String> ids) {
    observations++;
    observed = {...ids};
  }

  void update(List<FoodPost> posts) {
    rows = posts;
    notifyListeners();
  }

  void finishPage({List<FoodPost> newPosts = const [], bool fail = false}) {
    rows = [...rows, ...newPosts];
    loadingOlder = false;
    olderError = fail ? StateError('offline') : null;
    more = fail;
    _page?.complete();
    _page = null;
    notifyListeners();
  }

  @override
  Future<void> loadOlder() {
    olderLoads++;
    loadingOlder = true;
    olderError = null;
    _page = Completer<void>();
    notifyListeners();
    return _page!.future;
  }

  @override
  Future<void> refresh() async {
    refreshes++;
    offline = false;
    initialError = null;
    refreshError = null;
    headHint = false;
    if (refreshedRows != null) rows = refreshedRows!;
    notifyListeners();
  }

  void showHeadHint() {
    headHint = true;
    notifyListeners();
  }
}

class _Store extends SocialStore {
  _Store(this.home, this.followingView) {
    profileUserId = 'viewer';
    accountKind = 'reviewer';
    profileComplete = true;
  }

  final _Timeline home, followingView;
  int followingActivations = 0;

  @override
  FeedTimeline get homeTimeline => home;

  @override
  FeedTimeline get followingTimeline => followingView;

  @override
  void activateFollowingFeed() => followingActivations++;

  @override
  Future<void> refreshFeed({bool following = false}) =>
      (following ? followingView : home).refresh();

  void notifyNonFeedChange() {
    name = 'Private account name changed';
    notifyListeners();
  }

  void switchAccount() {
    profileUserId = 'other-viewer';
    notifyListeners();
  }
}

Future<_Store> _mount(
  WidgetTester tester, {
  List<FoodPost>? home,
  List<FoodPost>? following,
  String language = 'en',
  bool useShell = false,
  void Function(_Store)? configure,
  ValueNotifier<bool>? visible,
}) async {
  final store = _Store(
    _Timeline(home ?? _posts('home', 7)),
    _Timeline(following ?? _posts('following', 7)),
  );
  configure?.call(store);
  addTearDown(store.dispose);
  tester.view.physicalSize = const Size(414, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(language),
        theme: ThemeData.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: useShell
            ? SocialShell(onSignOut: () async {})
            : Scaffold(
                body: HomeFeed(onExplore: () {}, active: visible),
              ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

HomeFeedState _feed(WidgetTester tester) =>
    tester.state<HomeFeedState>(find.byType(HomeFeed));

Finder _tapKey(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('a timeline update cannot cancel a reverse drag between frames', (
    tester,
  ) async {
    final store = await _mount(tester, home: _posts('home', 20));
    final feed = _feed(tester);
    feed.scroll.jumpTo(1600);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(const Offset(190, 220));
    await drag.moveBy(const Offset(0, 55));
    await tester.pump();
    final before = feed.scroll.offset;
    store.home.update([...store.home.rows, _post('older')]);
    await drag.moveBy(const Offset(0, 65));
    await tester.pump();
    expect(feed.scroll.offset, closeTo(before - 65, 1));
    await drag.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(feed.scroll.offset, closeTo(before - 125, 1));
    await drag.up();
    await tester.pumpAndSettle();
  });
  testWidgets('refresh and newer loads leave the search area clear', (
    tester,
  ) async {
    final store = await _mount(tester);
    tester.view.physicalSize = const Size(320, 568);
    for (final newer in [true, false]) {
      store.home.loadingNewer = newer;
      store.home.refreshing = !newer;
      store.home.update(store.home.rows);
      await tester.pump();
      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(_tapKey('feed-loading-newer'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    store.home.refreshing = false;
    store.home.loadingInitial = true;
    store.home.update([]);
    await tester.pump();
    expect(_tapKey('feed-initial-loading'), findsOneWidget);
    store.home.loadingInitial = false;
    store.home.refreshedRows = _posts('fresh', 4);
    await _feed(tester).refresh();
    await tester.pumpAndSettle();
    expect(_tapKey('feed-initial-loading'), findsNothing);
    expect(_tapKey('fresh-0'), findsOneWidget);
    expect(store.home.refreshes, 1);
  });

  testWidgets(
    'For You ranks on refresh, preserves cursor order and leaves Following alone',
    (tester) async {
      final rows = [
        _post('coffee'),
        FoodPost(
          id: 'pizza',
          author: 'lina',
          caption: 'Pizza!',
          category: 'Pizza',
          media: 'assets/food/pizza.jpg',
        ),
      ];
      final store = await _mount(
        tester,
        home: rows,
        following: rows,
        configure: (s) => s.interests.add('Italian'),
      );
      String first() =>
          tester.widgetList<PostCard>(find.byType(PostCard)).first.post.id;
      expect(first(), 'pizza');
      expect(store.home.posts.first.id, 'coffee');
      store.interests
        ..clear()
        ..add('Coffee');
      store.home.update([...rows, _post('more')]);
      await tester.pumpAndSettle();
      expect(first(), 'pizza');
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(first(), 'coffee');
      await tester.tap(find.text('For you'));
      await tester.pumpAndSettle();
      expect(first(), 'pizza');
      await _feed(tester).refresh();
      await tester.pumpAndSettle();
      expect(first(), 'coffee');
    },
  );

  testWidgets(
    'small scrolls reuse live subscriptions and skip single-photo pagers',
    (tester) async {
      final store = await _mount(tester);
      final before = store.home.observations;
      for (var i = 1; i <= 10; i++) {
        _feed(tester).scroll.jumpTo(i.toDouble());
        await tester.pump();
      }
      expect(store.home.observations, before);
      expect(find.byType(PageView), findsNothing);
    },
  );

  testWidgets(
    'loading newer posts keeps the visible story stationary on every frame',
    (tester) async {
      final store = await _mount(tester);
      _feed(tester).scroll.jumpTo(320);
      await tester.pumpAndSettle();
      final anchor = _tapKey(store.home.observed.first);
      final before = tester.getTopLeft(anchor).dy;
      for (final loading in [true, false]) {
        store.home.loadingNewer = loading;
        store.home.update(store.home.rows);
        await tester.pump();
        expect(tester.getTopLeft(anchor).dy, closeTo(before, .1));
      }
      await tester.pumpAndSettle();
    },
  );
  testWidgets('both feed filters and the app tab preserve their own offsets', (
    tester,
  ) async {
    final store = await _mount(tester, useShell: true);
    final feed = _feed(tester);
    feed.scroll.jumpTo(720);
    await tester.pumpAndSettle();
    expect(store.home.observed, isNotEmpty);
    expect(store.followingActivations, 0);
    await tester.tap(_tapKey('feed-following'));
    await tester.pumpAndSettle();
    expect(store.followingActivations, 1);
    expect(store.home.observed, isEmpty);
    expect(feed.scroll.offset, 0);
    feed.scroll.jumpTo(1060);
    await tester.pumpAndSettle();
    await tester.tap(_tapKey('nav-Activity'));
    await tester.pumpAndSettle();
    expect(store.followingView.observed, isEmpty);
    await tester.tap(_tapKey('nav-Home'));
    await tester.pumpAndSettle();
    expect(feed.scroll.offset, closeTo(1060, 1));
    expect(store.followingView.observed, isNotEmpty);
    await tester.tap(_tapKey('feed-for-you'));
    await tester.pumpAndSettle();
    expect(feed.scroll.offset, closeTo(720, 1));
    expect(store.followingView.observed, isEmpty);
    expect(find.byType(PostCard).evaluate().length, lessThan(7));
  });

  testWidgets(
    'an unrelated store update does not rebuild the feed projection',
    (tester) async {
      final store = await _mount(tester, useShell: true);
      final reads = store.home.postReads;
      store.notifyNonFeedChange();
      await tester.pumpAndSettle();
      expect(store.home.postReads, reads);
    },
  );

  testWidgets(
    'a covered feed releases visible subscriptions until it returns',
    (tester) async {
      final store = await _mount(tester);
      final feed = _feed(tester);
      feed.scroll.jumpTo(720);
      await tester.pumpAndSettle();
      final observed = store.home.observed;
      expect(observed, isNotEmpty);

      final navigator = Navigator.of(feed.context);
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.home.observed, isEmpty);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(feed.scroll.offset, closeTo(720, 1));
      expect(store.home.observed, observed);
    },
  );

  testWidgets('hidden feed does not page and older failure preserves cards', (
    tester,
  ) async {
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final store = await _mount(
      tester,
      visible: visible,
      configure: (store) => store.home.more = true,
    );
    final feed = _feed(tester);
    visible.value = false;
    feed.scroll.jumpTo(feed.scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(store.home.observed, isEmpty);
    expect(store.home.olderLoads, 0);

    visible.value = true;
    await tester.pump();
    await tester.pump();
    expect(store.home.olderLoads, 1);
    await tester.pump(const Duration(milliseconds: 250));
    expect(store.home.olderLoads, 1);
    feed.scroll.jumpTo(feed.scroll.position.maxScrollExtent);
    await tester.pump();
    expect(_tapKey('feed-loading-older'), findsOneWidget);
    store.home.finishPage(fail: true);
    await tester.pump();
    feed.scroll.jumpTo(feed.scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(_tapKey('feed-older-error'), findsOneWidget);
    expect(find.byType(PostCard), findsWidgets);
    final retry = find.descendant(
      of: _tapKey('feed-older-error'),
      matching: find.widgetWithText(TextButton, 'Retry'),
    );
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    expect(store.home.olderLoads, 2);
    store.home.finishPage(newPosts: [_post('next-page')]);
    await tester.pumpAndSettle();
    expect(_tapKey('feed-older-error'), findsNothing);
    expect(store.home.rows.map((p) => p.id), contains('next-page'));
  });

  testWidgets('retries the offline first page with localized feedback', (
    tester,
  ) async {
    final store = await _mount(
      tester,
      language: 'ar',
      home: [],
      configure: (store) {
        store.home.offline = true;
        store.home.initialError = StateError('offline');
        store.home.refreshedRows = _posts('recovered', 3);
      },
    );
    final context = tester.element(find.byType(HomeFeed));
    final l = AppLocalizations.of(context);
    expect(find.text(l.feedOffline), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, l.retry));
    await tester.pumpAndSettle();
    expect(store.home.refreshes, 1);
    expect(find.text(l.feedOffline), findsNothing);
    expect(find.byType(PostCard), findsWidgets);
  });

  testWidgets(
    'head changes are signaled and resident-head eviction stays anchored',
    (tester) async {
      final store = await _mount(tester, home: _posts('home', 12));
      final feed = _feed(tester);
      // Move through the first rows before requesting the next resident page.
      for (final offset in [450.0, 900.0, 1350.0, 1800.0]) {
        feed.scroll.jumpTo(offset);
        await tester.pumpAndSettle();
      }
      final visibleId = store.home.observed.first;
      expect(visibleId, isNot('home-0'));
      final anchor = _tapKey(visibleId);
      final offset = tester.getTopLeft(anchor).dy;
      store.home.showHeadHint();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(anchor).dy, closeTo(offset, 1));
      expect(_tapKey('feed-new-posts'), findsOneWidget);

      store.home.update([...store.home.rows.skip(2), _post('next-page')]);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(anchor).dy, closeTo(offset, 1));

      store.home.refreshedRows = _posts('new', 5);
      await tester.tap(_tapKey('feed-new-posts'));
      await tester.pumpAndSettle();
      expect(feed.scroll.offset, closeTo(0, 1));
      expect(store.home.refreshes, 1);
      expect(_tapKey('new-0'), findsOneWidget);
    },
  );

  testWidgets(
    'an account change clears scroll state and visible subscriptions',
    (tester) async {
      final store = await _mount(tester);
      final feed = _feed(tester);
      await tester.tap(_tapKey('feed-following'));
      await tester.pumpAndSettle();
      feed.scroll.jumpTo(630);
      await tester.pumpAndSettle();
      expect(store.followingView.observed, isNotEmpty);
      store.switchAccount();
      await tester.pumpAndSettle();
      expect(store.followingView.observed, isEmpty);
      expect(feed.scroll.offset, 0);
      expect(store.home.observed, isNotEmpty);
    },
  );
}
