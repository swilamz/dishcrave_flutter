import 'dish_pick.dart';
import 'community_search.dart';
import 'taste_match.dart';
import 'business_profile_switcher.dart';

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show ProcessInfo;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'feed_timeline.dart';
import 'feed_ranking.dart';
import 'remote_media_image.dart';

import 'business_place_card.dart';
import 'verification_email_ui.dart';
import 'business.dart';
import 'relative_time.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'package:flutter/material.dart';

import 'inline_loading.dart';

import 'social_models.dart';
import 'social_store.dart';
import 'social_actor.dart';
import 'widgets.dart';
import 'post_widgets.dart';
import 'profile.dart';
import 'composer.dart';
import 'restaurant_picker.dart';
import 'restaurant_catalog.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_filters_sheet.dart';
import 'restaurant_recommendation_shelf.dart';
import 'restaurant_map.dart';
import 'restaurant_map_data.dart';
import 'restaurant_logo.dart';
import 'ios_refresh.dart';
import 'product_telemetry.dart';

class SocialShell extends StatefulWidget {
  const SocialShell({super.key, required this.onSignOut, this.initialTab = 0});
  final Future<void> Function() onSignOut;
  final int initialTab;
  @override
  State<SocialShell> createState() => _SocialShellState();
}

class _SocialShellState extends State<SocialShell> {
  late int tab = widget.initialTab.clamp(0, 4);
  late final pages = PageController(initialPage: tab);
  final homeKey = GlobalKey<HomeFeedState>();
  late final homeActive = ValueNotifier(tab == 0);
  late final home = HomeFeed(
    key: homeKey,
    active: homeActive,
    onExplore: _openExplore,
  );

  void _openExplore() {
    if (SocialScope.read(context).isBusinessContext) {
      ProductTelemetry.instance.log(ProductEvent.exploreOpened);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              const Scaffold(body: SafeArea(child: ExploreScreen())),
        ),
      );
      return;
    }
    selectTab(1);
  }

  void selectTab(int value) {
    FocusScope.of(context).unfocus();
    if (value == 0 && tab == 0) {
      homeKey.currentState?.returnToTop();
      return;
    }
    if (value == 1) {
      final store = SocialScope.read(context);
      if (!store.isBusinessContext) {
        if (tab != 1) ProductTelemetry.instance.log(ProductEvent.exploreOpened);
        store.connectDiscovery();
      }
    }
    setState(() => tab = value);
    homeActive.value = value == 0;
    pages.jumpToPage(value);
  }

  Future<void> createMenu() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final store = SocialScope.read(context);
    var principal = store.authorContext;
    if (principal.business) {
      if (principal.restaurantId == null &&
          store.managedBusinesses.length > 1) {
        final uid = principal.uid;
        if (!await showProfileSwitcher(context, businessOnly: true) ||
            !mounted ||
            store.profileUserId != uid) {
          return;
        }
        principal = store.authorContext;
      }
      final id = principal.restaurantId;
      if (id == null) {
        final l = AppLocalizations.of(context);
        notice(
          context,
          store.businessContextLoading
              ? l.storyBusinessLoading
              : l.storyBusinessUnavailable,
        );
        return;
      }
      if (!await openBusinessStory(context, id) ||
          !mounted ||
          store.profileUserId != principal.uid) {
        return;
      }
      if (store.activeBusiness?.id == id) {
        selectTab(4);
      } else {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => RestaurantBusinessProfile(id: id)),
        );
      }
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  AppLocalizations.of(context).completion8,
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: BrandIcon(
                  Icons.collections_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(AppLocalizations.of(context).ui24),
                subtitle: Text(AppLocalizations.of(context).ui70),
                trailing: const BrandIcon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, 'post'),
              ),
              ListTile(
                leading: BrandIcon(
                  Icons.rate_review_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(AppLocalizations.of(context).ui96),
                subtitle: Text(AppLocalizations.of(context).ui13),
                trailing: const BrandIcon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, 'review'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null || store.authorContext != principal) return;
    if (action == 'post') {
      selectTab(2);
      return;
    }
    final place = await pickRestaurant(context);
    if (!mounted || place == null || store.authorContext != principal) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RestaurantBusinessProfile(id: place.id),
      ),
    );
  }

  @override
  void dispose() {
    pages.dispose();
    homeActive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final activeBusiness = s.activeBusiness;
    final businessContext = s.isBusinessContext;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                if (s.error != null)
                  MaterialBanner(
                    content: Text(
                      s.error!.contains('following') ||
                              s.error!.contains('social activity') ||
                              s.error!.contains('notification')
                          ? AppLocalizations.of(context).bizLoadError
                          : s.error!,
                    ),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          s.dismissError();
                          final id = s.profileUserId;
                          if (id != null) {
                            await s.beginProfile(
                              userId: id,
                              suggestedName: s.name,
                              provider: s.draft.provider,
                            );
                          }
                        },
                        child: Text(AppLocalizations.of(context).retry),
                      ),
                    ],
                  ),
                Expanded(
                  child: PageView(
                    controller: pages,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      home,
                      businessContext
                          ? BusinessDashboard(onProfile: () => selectTab(4))
                          : const ExploreScreen(),
                      CreateScreen(
                        active: tab == 2,
                        onPublished: () => selectTab(4),
                      ),
                      const ActivityScreen(),
                      ProfileScreen(
                        onSignOut: widget.onSignOut,
                        onDashboard: () => selectTab(1),
                      ),
                    ].map((child) => _RetainedTab(child: child)).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              border: Border(
                top: BorderSide(color: Theme.of(context).colorScheme.surface),
              ),
            ),
            height:
                58 +
                (MediaQuery.textScalerOf(context).scale(10) - 10).clamp(0, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(
                  children: List.generate(5, (i) {
                    final label = [
                      'Home',
                      businessContext ? 'Dashboard' : 'Explore',
                      'Create',
                      'Activity',
                      'Profile',
                    ][i];
                    final icon = [
                      Icons.home_outlined,
                      businessContext
                          ? Icons.storefront_outlined
                          : Icons.explore_outlined,
                      Icons.add,
                      Icons.favorite_border,
                      businessContext
                          ? Icons.storefront_outlined
                          : Icons.person_outline,
                    ][i];
                    return Expanded(
                      child: Semantics(
                        selected: tab == i,
                        button: true,
                        child: InkWell(
                          key: ValueKey('nav-$label'),
                          onTap: () => i == 2 ? createMenu() : selectTab(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (i == 2)
                                BrandIcon(
                                  icon,
                                  color: Theme.of(context).colorScheme.tertiary,
                                  size: 28,
                                )
                              else if (i == 4 && activeBusiness != null)
                                RestaurantLogo(
                                  activeBusiness,
                                  size: 25,
                                  radius: 7,
                                  decodeWidth: 75,
                                )
                              else
                                Badge(
                                  isLabelVisible: i == 3 && s.unread > 0,
                                  smallSize: 6,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .tertiary,
                                  child: BrandIcon(
                                    icon,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    size: 25,
                                  ),
                                ),
                              const SizedBox(height: 3),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    [
                                      AppLocalizations.of(context).home,
                                      businessContext
                                          ? AppLocalizations.of(context)
                                                .bizDashboard
                                          : AppLocalizations.of(context)
                                                .explore,
                                      AppLocalizations.of(context).create,
                                      AppLocalizations.of(context).activity,
                                      AppLocalizations.of(context).profile,
                                    ][i],
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: tab == i
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: tab == i
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                          : Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeFeed extends StatefulWidget {
  const HomeFeed({super.key, required this.onExplore, this.active});

  final VoidCallback onExplore;
  final ValueListenable<bool>? active;

  @override
  State<HomeFeed> createState() => HomeFeedState();
}

class HomeFeedState extends State<HomeFeed> with WidgetsBindingObserver {
  static const _traceFrames = bool.fromEnvironment('DISHCRAVE_FEED_TIMINGS');
  SocialStore? _store;
  FeedTimeline? _timeline;
  String? _viewer;
  bool _following = false, _routeCurrent = true;
  bool _foreground = true;
  bool _inspectionScheduled = false;
  bool _observationsDirty = true;
  bool? _prefetchDirection;
  final _preloader = FeedPreloader();
  int _session = 0;
  _FeedViewport _forYou = _FeedViewport();
  _FeedViewport _followingFeed = _FeedViewport();
  Set<String> _observed = const {};
  int _frames = 0, _slowFrames = 0, _maxBuild = 0, _maxRaster = 0;
  int _frameBudget = 16667;

  _FeedViewport get _viewport => _following ? _followingFeed : _forYou;
  ScrollController get scroll => _viewport.scroll;
  bool get _present =>
      _foreground && _routeCurrent && (widget.active?.value ?? true);

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    final lifecycle = binding.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    binding.addObserver(this);
    widget.active?.addListener(_activityChanged);
    if (_traceFrames) SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _prefetchDirection = null;
    final store = SocialScope.read(context);
    if (!identical(_store, store)) {
      _store?.removeListener(_storeChanged);
      _store = store;
      _viewer = store.profileUserId;
      store.addListener(_storeChanged);
      _bindTimeline();
    }
    if (_traceFrames) {
      final rate = View.of(context).display.refreshRate;
      _frameBudget = rate > 0 ? (1000000 / rate).round() : 16667;
    }
    _activityChanged();
  }

  @override
  void didUpdateWidget(HomeFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.active, widget.active)) {
      oldWidget.active?.removeListener(_activityChanged);
      widget.active?.addListener(_activityChanged);
      _activityChanged();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.active?.removeListener(_activityChanged);
    _store?.removeListener(_storeChanged);
    _timeline?.removeListener(_timelineChanged);
    if (_observed.isNotEmpty) _timeline?.observePosts(const {});
    _preloader.cancel();
    _forYou.dispose();
    _followingFeed.dispose();
    if (_traceFrames) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _activityChanged();
  }

  @override
  void didHaveMemoryPressure() {
    _preloader.cancel();
    _store?.remotePosts?.media.clearCache();
  }

  void _storeChanged() {
    final store = _store!;
    if (_viewer != store.profileUserId) {
      _clearObservation();
      _viewer = store.profileUserId;
      _session++;
      final previousForYou = _forYou;
      final previousFollowing = _followingFeed;
      _forYou = _FeedViewport();
      _followingFeed = _FeedViewport();
      _following = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previousForYou.dispose();
        previousFollowing.dispose();
      });
      _bindTimeline();
      setState(() {});
    } else if (_bindTimeline() || _timeline == null) {
      // Only a new timeline or a legacy local feed needs a global-store update.
      setState(() {});
    }
    _scheduleViewportInspection();
  }

  bool _bindTimeline() {
    final next = _following ? _store?.followingTimeline : _store?.homeTimeline;
    if (identical(_timeline, next)) return false;
    _timeline?.removeListener(_timelineChanged);
    _clearObservation();
    _timeline = next;
    next?.addListener(_timelineChanged);
    return true;
  }

  void _select(bool following) {
    if (following == _following) return;
    if (following) _store?.activateFollowingFeed();
    _clearObservation();
    setState(() {
      _following = following;
      _bindTimeline();
      _frames = _slowFrames = _maxBuild = _maxRaster = 0;
    });
    _scheduleViewportInspection();
  }

  void _activityChanged() {
    if (!_present) {
      _clearObservation();
      return;
    }
    _scheduleViewportInspection();
  }

  void _clearObservation() {
    _preloader.cancel();
    _observationsDirty = true;
    _viewport.activePosts(const {});
    if (_observed.isEmpty) return;
    _observed = const {};
    _timeline?.observePosts(_observed);
  }

  void _timelineChanged() {
    _observationsDirty = true;
    final viewport = _viewport;
    final rows = _timeline?.posts;
    final current = rows == null || _following
        ? rows
        : viewport.order.present(rows, _store!);
    if (_present &&
        current != null &&
        !identical(current, viewport.posts) &&
        !viewport.resetOnRefresh &&
        viewport.scroll.hasClients &&
        viewport.scroll.position.hasContentDimensions &&
        viewport.scroll.offset > viewport.scroll.position.minScrollExtent) {
      viewport.prepareAnchor(current);
    }
    setState(() {});
    _scheduleViewportInspection();
  }

  void _scheduleViewportInspection() {
    if (_inspectionScheduled || !_present) return;
    if (_traceFrames) _viewport.firstVisibleCard ??= Stopwatch()..start();
    _inspectionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inspectionScheduled = false;
      if (!mounted || !_present) return;
      final viewport = _viewport;
      if (!viewport.scroll.hasClients ||
          !viewport.scroll.position.hasContentDimensions) {
        return;
      }
      viewport.restoreAnchor();
      final visible = viewport.visibleRows().map((row) => row.id).toSet();
      final changed = _observationsDirty || !setEquals(_observed, visible);
      if (changed) {
        _observationsDirty = false;
        _observed = visible;
        viewport.activePosts(visible);
        _timeline?.observePosts(visible);
      }
      if (changed || _prefetchDirection != viewport.towardNewer) {
        _prefetchDirection = viewport.towardNewer;
        _warmNext(viewport, visible);
      }
      final firstCard = viewport.firstVisibleCard;
      if (_traceFrames && visible.isNotEmpty && firstCard?.isRunning == true) {
        firstCard!.stop();
        developer.Timeline.instantSync(
          'dishcrave.feed.firstVisibleCard',
          arguments: {
            ..._timingContext(),
            'elapsedMicros': firstCard.elapsedMicroseconds,
          },
        );
      }
      _pageNearBoundary(viewport);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _warmNext(_FeedViewport viewport, Set<String> visible) {
    final client = _store?.remotePosts?.media;
    if (client == null || visible.isEmpty) return _preloader.cancel();
    final back = viewport.towardNewer;
    final index =
        viewport.indices[back ? visible.first : visible.last]! +
        (back ? -1 : 1);
    if (index < 0 || index >= viewport.posts.length) return _preloader.cancel();
    final post = viewport.posts[index];
    if (!post.media.startsWith('local-media:')) return _preloader.cancel();
    final size = post.video
        ? 480
        : mediaDecodeSize(
            context.size!.width * MediaQuery.devicePixelRatioOf(context),
          );
    _preloader.warm(
      context,
      client,
      post.media.substring(12),
      thumbnail: size <= 480,
      size: size,
    );
  }

  void _pageNearBoundary(_FeedViewport viewport) {
    final timeline = _timeline;
    if (timeline == null ||
        timeline.loadingInitial ||
        timeline.refreshing ||
        timeline.loadingOlder ||
        timeline.loadingNewer ||
        timeline.allLoadedPostsHidden) {
      return;
    }
    final position = viewport.scroll.position;
    final distance = position.viewportDimension * .8;
    if (viewport.towardNewer &&
        timeline.hasNewer &&
        timeline.newerError == null &&
        position.extentBefore <= distance) {
      unawaited(timeline.loadNewer());
    } else if (timeline.hasOlder &&
        timeline.olderError == null &&
        position.extentAfter <= distance) {
      unawaited(timeline.loadOlder());
    }
  }

  Future<void> refresh({bool revealHead = false}) async {
    final timeline = _timeline;
    final viewport = _viewport;
    if (timeline == null) {
      await _store!.refreshFeed(following: _following);
      return;
    }
    if (viewport.resetOnRefresh) return;
    viewport
      ..resetOnRefresh = true
      ..clearAnchor();
    try {
      await _store!.refreshFeed(following: _following);
      if (mounted &&
          timeline.refreshError == null &&
          timeline.initialError == null) {
        setState(viewport.order.reset);
      }
      if (mounted &&
          revealHead &&
          timeline.refreshError == null &&
          timeline.initialError == null) {
        viewport.scroll.resetOffset();
      }
    } finally {
      viewport.resetOnRefresh = false;
      if (mounted) _scheduleViewportInspection();
    }
  }

  Future<void> returnToTop() async {
    if (!scroll.hasClients) return;
    final timeline = _timeline;
    if (timeline != null && (timeline.hasNewer || timeline.newPostsAvailable)) {
      await refresh(revealHead: true);
      return;
    }
    final top = scroll.position.minScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(top);
    } else {
      await scroll.animateTo(
        top,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onTimings(List<FrameTiming> frames) {
    if (!_present ||
        !scroll.hasClients ||
        !scroll.position.isScrollingNotifier.value) {
      return;
    }
    for (final frame in frames) {
      final build = frame.buildDuration.inMicroseconds;
      final raster = frame.rasterDuration.inMicroseconds;
      _frames++;
      _maxBuild = math.max(_maxBuild, build);
      _maxRaster = math.max(_maxRaster, raster);
      if (build > _frameBudget || raster > _frameBudget) _slowFrames++;
      if (_frames == 120) {
        developer.Timeline.instantSync(
          'dishcrave.feed.scrollFrames',
          arguments: {
            ..._timingContext(),
            'frames': _frames,
            'budgetMicros': _frameBudget,
            'framesOverBudget': _slowFrames,
            'maxBuildMicros': _maxBuild,
            'maxRasterMicros': _maxRaster,
          },
        );
        _frames = _slowFrames = _maxBuild = _maxRaster = 0;
      }
    }
  }

  Map<String, Object?> _timingContext() {
    int? residentBytes;
    if (!kIsWeb) {
      try {
        residentBytes = ProcessInfo.currentRss;
      } on UnsupportedError {
        // Process memory is unavailable on some targets.
      }
    }
    return {
      'feed': _following ? 'following' : 'forYou',
      'residentPosts': _viewport.posts.length,
      'visiblePosts': _observed.length,
      'decodedImageCacheBytes':
          PaintingBinding.instance.imageCache.currentSizeBytes,
      'rssBytes': residentBytes,
    };
  }

  List<FoodPost> _localPosts(SocialStore store) => !_following
      ? store.recommended
      : store.posts
            .where(
              (post) =>
                  store.following.contains(post.author) ||
                  (post.authorRestaurantId != null &&
                      store.followedRestaurants.contains(
                        post.authorRestaurantId,
                      )) ||
                  (post.businessRestaurantId != null &&
                      store.followedRestaurants.contains(
                        post.businessRestaurantId,
                      )) ||
                  post.author == 'me' ||
                  post.author == store.profileUserId,
            )
            .toList();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final timeline = _timeline;
    final viewport = _viewport;
    final raw = timeline?.posts ?? _localPosts(_store!);
    final posts = _following ? raw : viewport.order.present(raw, _store!);
    final hiddenPageAction = timeline == null || !timeline.hasHiddenPosts
        ? null
        : timeline.hasOlder
        ? timeline.loadOlder
        : timeline.hasNewer
        ? timeline.loadNewer
        : null;
    viewport.present(posts);
    final networkWarning =
        timeline?.offline == true || timeline?.refreshError != null;
    _scheduleViewportInspection();

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) _scheduleViewportInspection();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            if (notification is UserScrollNotification &&
                notification.direction != ScrollDirection.idle) {
              viewport.towardNewer =
                  notification.direction == ScrollDirection.forward;
            }
            _scheduleViewportInspection();
          }
          return false;
        },
        child: CustomScrollView(
          controller: viewport.scroll,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          key: ValueKey('home-feed-$_session-$_following'),
          slivers: [
            IosRefreshControl(onRefresh: refresh),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 8, 0),
                child: Row(
                  children: [
                    const BrandLogo(width: 140),
                    const Spacer(),
                    if (networkWarning && posts.isNotEmpty)
                      IconButton(
                        tooltip: timeline?.offline == true
                            ? l.feedOffline
                            : l.feedRefreshFailed,
                        onPressed: () => refresh(revealHead: true),
                        icon: const BrandIcon(Icons.cloud_off_outlined),
                      ),
                    IconButton(
                      tooltip: l.ui26,
                      onPressed: widget.onExplore,
                      icon: BrandIcon(
                        Icons.search,
                        color: theme.colorScheme.primary,
                        size: 27,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            PinnedHeaderSliver(
              child: Material(
                key: viewport.header,
                color: theme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Row(
                    children: [
                      Expanded(child: _tab(context, l.forYou, false)),
                      Expanded(child: _tab(context, l.following, true)),
                      if (timeline?.newPostsAvailable == true)
                        SizedBox.square(
                          dimension: 48,
                          child: IconButton(
                            key: const ValueKey('feed-new-posts'),
                            tooltip: l.feedNewPosts,
                            onPressed: () => refresh(revealHead: true),
                            icon: const BrandIcon(Icons.arrow_upward),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 6)),
            if (_store!.remotePosts != null && _store!.profileUserId != null)
              const SliverToBoxAdapter(child: DishPickEntry()),
            if (timeline?.loadingInitial == true && posts.isEmpty)
              const SliverToBoxAdapter(
                child: InlineLoading(key: ValueKey('feed-initial-loading')),
              )
            else if (posts.isEmpty && timeline?.initialError != null)
              SliverToBoxAdapter(
                child: _FeedRetry(
                  key: const ValueKey('feed-initial-error'),
                  text: timeline?.offline == true
                      ? l.feedOffline
                      : l.feedLoadFailed,
                  onRetry: refresh,
                ),
              )
            else if (posts.isEmpty)
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    EmptyState(
                      _following ? l.ui40 : l.feedEmpty,
                      _following ? l.ui30 : l.feedEmptyDetail,
                      icon: _following
                          ? Icons.people_outline
                          : Icons.dynamic_feed_outlined,
                    ),
                    TextButton(
                      onPressed:
                          timeline?.loadingOlder == true ||
                              timeline?.loadingNewer == true
                          ? null
                          : hiddenPageAction ?? widget.onExplore,
                      child: Text(
                        hiddenPageAction == null ? l.ui25 : l.bizLoadMore,
                      ),
                    ),
                  ],
                ),
              ),
            if (timeline?.newerError != null)
              SliverToBoxAdapter(
                child: _FeedRetry(
                  key: const ValueKey('feed-newer-error'),
                  text: l.feedMoreFailed,
                  onRetry: timeline!.loadNewer,
                ),
              ),
            SliverList.builder(
              itemCount: posts.length,
              findChildIndexCallback: (key) =>
                  key is _FeedRowKey ? viewport.indices[key.postId] : null,
              itemBuilder: (_, index) => viewport.card(
                posts[index],
                trackVisibility:
                    timeline != null ||
                    posts[index].attachments.any((item) => item.video),
              ),
            ),
            if (timeline?.loadingOlder == true)
              const SliverToBoxAdapter(
                child: InlineLoading(key: ValueKey('feed-loading-older')),
              )
            else if (timeline?.olderError != null)
              SliverToBoxAdapter(
                child: _FeedRetry(
                  key: const ValueKey('feed-older-error'),
                  text: l.feedMoreFailed,
                  onRetry: timeline!.loadOlder,
                ),
              )
            else if (posts.isNotEmpty && timeline?.hasOlder != true)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    l.completion41,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, String label, bool following) {
    final selected = _following == following;
    final palette = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey(following ? 'feed-following' : 'feed-for-you'),
        onTap: () => _select(following),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 45),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected
                        ? (palette.brightness == Brightness.dark
                              ? palette.onSurface
                              : palette.primary)
                        : palette.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            AnimatedFractionallySizedBox(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              widthFactor: selected ? .56 : 0,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: palette.tertiary,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedRetry extends StatelessWidget {
  const _FeedRetry({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center),
        TextButton(
          onPressed: onRetry,
          child: Text(AppLocalizations.of(context).retry),
        ),
      ],
    ),
  );
}

class _FeedRowKey extends GlobalKey {
  const _FeedRowKey(this.postId) : super.constructor();
  final String postId;
}

typedef _FeedRow = ({String id, double offset, double height});

class _FeedViewport {
  final order = ForYouOrder();
  final scroll = _RememberingFeedScroll();
  final header = GlobalKey();
  Stopwatch? firstVisibleCard;
  final _rowKeys = <String, _FeedRowKey>{};
  final _cards = <String, ({FoodPost post, Widget child, bool tracked})>{};
  final _engagement = <String, ValueNotifier<bool>>{};
  final _heights = <String, double>{};
  Set<String> _activePostIds = const {};
  List<FoodPost> posts = const [];
  Map<String, int> indices = const {};
  bool towardNewer = false, resetOnRefresh = false;
  _FeedRow? _anchor;

  void dispose() {
    scroll.dispose();
    for (final active in _engagement.values) {
      active.dispose();
    }
  }

  void activePosts(Set<String> ids) {
    for (final id in _activePostIds.difference(ids)) {
      _engagement[id]?.value = false;
    }
    for (final id in ids.difference(_activePostIds)) {
      _engagement[id]?.value = true;
    }
    _activePostIds = ids;
  }

  void present(List<FoodPost> next) {
    if (identical(posts, next)) return;
    posts = next;
    indices = {for (var i = 0; i < next.length; i++) next[i].id: i};
    _cards.removeWhere((id, _) => !indices.containsKey(id));
    _rowKeys.removeWhere((id, _) => !indices.containsKey(id));
    for (final id in _engagement.keys.toList()) {
      if (!indices.containsKey(id)) _engagement.remove(id)!.dispose();
    }
  }

  Widget card(FoodPost post, {required bool trackVisibility}) {
    final cached = _cards[post.id];
    if (identical(cached?.post, post) && cached!.tracked == trackVisibility) {
      return cached.child;
    }
    final key = _rowKeys.putIfAbsent(post.id, () => _FeedRowKey(post.id));
    final child = KeyedSubtree(
      key: key,
      child: trackVisibility
          ? ValueListenableBuilder(
              valueListenable: _engagement.putIfAbsent(
                post.id,
                () => ValueNotifier(_activePostIds.contains(post.id)),
              ),
              builder: (_, active, _) => PostCard(
                post,
                key: ValueKey(post.id),
                engagementActive: active,
                inlineVideo: true,
              ),
            )
          : PostCard(post, key: ValueKey(post.id), inlineVideo: true),
    );
    _cards[post.id] = (post: post, child: child, tracked: trackVisibility);
    return child;
  }

  _FeedRow? _measure(_FeedRowKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    final offset = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    return (id: key.postId, offset: offset, height: box.size.height);
  }

  List<_FeedRow> visibleRows() {
    if (!scroll.hasClients || !scroll.position.hasContentDimensions) {
      return const [];
    }
    final headerBox = header.currentContext?.findRenderObject();
    final headerViewport = headerBox == null
        ? null
        : RenderAbstractViewport.maybeOf(headerBox);
    final top =
        headerBox is RenderBox && headerBox.hasSize && headerViewport != null
        ? headerBox
              .localToGlobal(
                Offset(0, headerBox.size.height),
                ancestor: headerViewport,
              )
              .dy
        : 0.0;
    final bottom = scroll.position.viewportDimension;
    final visible = <_FeedRow>[];
    for (final key in _rowKeys.values) {
      final row = _measure(key);
      if (row == null) continue;
      if (_heights[row.id] != row.height) _heights[row.id] = row.height;
      if (_heights.length > 384) _heights.remove(_heights.keys.first);
      if (row.offset + row.height > math.max(0, top) && row.offset < bottom) {
        visible.add(row);
      }
    }
    return visible..sort((a, b) => a.offset.compareTo(b.offset));
  }

  void prepareAnchor(List<FoodPost> next) {
    final retained = next.map((post) => post.id).toSet();
    final anchor = _anchor != null && retained.contains(_anchor!.id)
        ? _anchor
        : visibleRows().where((row) => retained.contains(row.id)).firstOrNull;
    if (anchor == null) return;
    final before = posts
        .takeWhile((post) => post.id != anchor.id)
        .map((post) => post.id)
        .toSet();
    final after = next
        .takeWhile((post) => post.id != anchor.id)
        .map((post) => post.id)
        .toSet();
    final inserted = after.difference(before),
        removed = before.difference(after);
    if (inserted.isEmpty && removed.isEmpty) {
      clearAnchor();
      return;
    }
    _anchor = anchor;
    final estimate = _heights.isEmpty
        ? anchor.height
        : _heights.values.reduce((a, b) => a + b) / _heights.length;
    double extent(Iterable<String> ids) =>
        ids.fold(0.0, (height, id) => height + (_heights[id] ?? estimate));
    scroll.correctOnLayout(extent(inserted) - extent(removed));
  }

  void clearAnchor() {
    _anchor = null;
    scroll.correctOnLayout(null);
  }

  void restoreAnchor() {
    final anchor = _anchor;
    if (anchor == null) return;
    clearAnchor();
    final key = _rowKeys[anchor.id];
    if (key == null) return;
    final row = _measure(key);
    if (row == null) return;
    final position = scroll.position;
    // A post-frame jump cancels a drag or fling and undoes movement since
    // prepareAnchor. While moving, use only the relative layout correction.
    if (position.isScrollingNotifier.value) return;
    final corrected = (position.pixels + row.offset - anchor.offset).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((corrected - position.pixels).abs() > .5) scroll.jumpTo(corrected);
  }
}

class _RememberingFeedScroll extends ScrollController {
  _RememberingFeedScroll() : super(keepScrollOffset: false);

  double _offset = 0;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _FeedScrollPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    initialPixels: _offset,
  );

  @override
  void detach(ScrollPosition position) {
    if (position.hasPixels) {
      _offset = position.hasContentDimensions
          ? math.max(position.minScrollExtent, position.pixels)
          : position.pixels;
    }
    super.detach(position);
  }

  void correctOnLayout(double? delta) {
    if (hasClients) (position as _FeedScrollPosition).correction = delta;
  }

  void resetOffset() {
    _offset = 0;
    if (hasClients) jumpTo(position.minScrollExtent);
  }
}

class _FeedScrollPosition extends ScrollPositionWithSingleContext {
  _FeedScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
  }) : super(keepScrollOffset: false);

  double? correction;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final delta = correction;
    correction = null;
    if (delta != null) {
      final constrained = (pixels + delta).clamp(
        minScrollExtent,
        maxScrollExtent,
      );
      if ((constrained - pixels).abs() > .5) {
        correctPixels(constrained);
        return false; // Re-layout in the same frame with the preserved anchor.
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, this.mapSource});
  final RestaurantMapSource? mapSource;
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String query = '', category = 'All', section = 'For you';
  RestaurantFilters filters = noRestaurantFilters;
  final search = TextEditingController();
  bool mapOpened = false;
  RestaurantCatalog? _catalog;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _recommendationBookmarks;
  (FirebaseFirestore?, String?)? _catalogIdentity;
  Timer? _searchDebounce;
  bool _searchOutcomeRecorded = true;

  Stream<RestaurantMapSnapshot> _mapSource() =>
      Stream.value((restaurants: [], fromCache: false));

  void _loadCatalogIfNeeded() {
    if (_catalog case final catalog?
        when catalog.rows == null && !catalog.failed) {
      if (section == 'For you' ||
          mapOpened ||
          section == 'Places' ||
          query.trim().isNotEmpty) {
        unawaited(
          catalog.loadMore(
            batches: section == 'For you' && query.trim().isEmpty ? 1 : 3,
          ),
        );
      }
    }
  }

  void _updateCatalogSearch() => _catalog?.setSearching(
    normalizeRestaurantSearch(query).isNotEmpty ||
        category != 'All' ||
        filters != noRestaurantFilters,
  );

  void _updateSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      _applySearch(value);
    });
  }

  void _applySearch(String value) {
    final normalized = normalizeRestaurantSearch(value);
    if (normalizeRestaurantSearch(query) != normalized) {
      _searchOutcomeRecorded = normalized.isEmpty || _catalog == null;
      if (!_searchOutcomeRecorded) {
        ProductTelemetry.instance.log(ProductEvent.restaurantSearch);
      }
    }
    setState(() => query = value);
    _updateCatalogSearch();
    _loadCatalogIfNeeded();
    _trackSearchOutcome();
  }

  void _trackSearchOutcome() {
    final catalog = _catalog;
    if (_searchOutcomeRecorded ||
        !ProductTelemetry.instance.usage ||
        catalog == null ||
        section == 'Map') {
      return;
    }
    final matches =
        catalog.rows?.any(
          (row) => matchesBusinessPlace(row, query, category, filters: filters),
        ) ==
        true;
    if (!matches && (!catalog.complete || catalog.failed || catalog.cached)) {
      return;
    }
    _searchOutcomeRecorded = true;
    ProductTelemetry.instance.log(
      matches ? ProductEvent.searchResultsShown : ProductEvent.searchEmpty,
    );
  }

  void _clearSearch({bool resetCategory = false}) {
    _searchDebounce?.cancel();
    search.clear();
    _searchOutcomeRecorded = true;
    setState(() {
      query = '';
      if (resetCategory) {
        category = 'All';
        filters = noRestaurantFilters;
      }
    });
    if (resetCategory) _catalog?.watchOpeningTimes(false);
    _updateCatalogSearch();
  }

  void _selectSection(String value) {
    FocusScope.of(context).unfocus();
    setState(() {
      section = value;
      if (value == 'Map') mapOpened = true;
    });
    _loadCatalogIfNeeded();
    _trackSearchOutcome();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    store.connectDiscovery();
    final db = store.remotePosts?.db;
    final identity = (db, store.profileUserId);
    if (_catalogIdentity != identity) {
      _catalogIdentity = identity;
      _catalog?.dispose();
      filters = noRestaurantFilters;
      _catalog = db == null || store.profileUserId == null
          ? null
          : RestaurantCatalog.firestore(db);
      _recommendationBookmarks = db == null || store.profileUserId == null
          ? null
          : db
                .collection('users/${store.profileUserId}/savedRestaurants')
                .orderBy('createdAt', descending: true)
                .limit(30)
                .snapshots();
      _catalog?.addListener(_trackSearchOutcome);
      _searchOutcomeRecorded = true;
      _updateCatalogSearch();
      _loadCatalogIfNeeded();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _catalog?.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final q = query.trim().toLowerCase();
    final remote = s.remotePosts;
    final viewer = s.profileUserId;
    final normalized = normalizeRestaurantSearch(q);
    final onlineSearch =
        normalized.isNotEmpty && remote != null && viewer != null;
    final searchKey = (
      viewer,
      s.accountSessionVersion,
      normalized,
      category,
      section,
      _searchVersion,
    );
    Widget peopleResults() => CommunityResults<Creator>(
      key: ValueKey(('people', searchKey)),
      load: (after) => remote!.searchCommunity(
        viewer: viewer!,
        query: q,
        kind: 'people',
        after: after,
        decodeRow: searchCreator,
      ),
      id: (c) => c.id,
      builder: (rows) =>
          creatorList(s, rows.where((c) => !s.isBlocked(c.id)).toList()),
    );
    final posts = s.discoveryPosts
        .where(
          (p) =>
              (category == 'All' || p.category == category) &&
              ('${p.caption} ${p.category} ${placeFor(p)?.name ?? ''} ${p.location}')
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
    final people =
        <String, Creator>{
              for (final p in s.discoveryPosts)
                if (!p.demo && p.author != 'me' && p.authorRestaurantId == null)
                  p.author: Creator(
                    p.author,
                    p.authorName,
                    p.authorHandle,
                    '',
                    '',
                  ),
            }.values
            .where((c) => '${c.name} ${c.handle}'.toLowerCase().contains(q))
            .toList();
    return IosRefreshView(
      key: const PageStorageKey('explore'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      onRefresh: () {
        if (onlineSearch) setState(() => _searchVersion++);
        if (section == 'Creators') setState(() => _tasteRefresh++);
        return _catalog?.pullToRefresh() ?? s.refreshFeed();
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).completion25,
                style: Theme.of(context).textTheme.headlineMedium!
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context).completion26,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: search,
                onChanged: _updateSearch,
                textInputAction: TextInputAction.search,
                onSubmitted: (value) {
                  _searchDebounce?.cancel();
                  _applySearch(value);
                },
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context).ui33,
                  prefixIcon: BrandIcon(
                    Icons.search,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  suffixIcon: ValueListenableBuilder(
                    valueListenable: search,
                    builder: (context, value, _) => value.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: AppLocalizations.of(context).ui15,
                            onPressed: _clearSearch,
                            icon: const BrandIcon(Icons.close),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (s.remotePosts != null && s.profileUserId != null)
          const DishPickEntry(),
        CategoryStrip(
          selected: category,
          onSelect: (v) {
            setState(() => category = v);
            _updateCatalogSearch();
            _trackSearchOutcome();
          },
        ),
        if (_catalog case final catalog?
            when section != 'Places' &&
                section != 'Map' &&
                query.trim().isNotEmpty)
          BusinessPlacesList(
            query: query,
            category: category,
            filters: filters,
            catalog: catalog,
            compact: true,
            onClear: () => _clearSearch(resetCategory: true),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['For you', 'Trending', 'Places', 'Map', 'Creators']
                  .map(
                    (v) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(discoveryLabel(context, v)),
                        showCheckmark: false,
                        selected: section == v,
                        onSelected: (_) => _selectSection(v),
                        selectedColor: Theme.of(context).colorScheme.primary,
                        labelStyle: TextStyle(
                          color: section == v
                              ? Theme.of(context).colorScheme.onPrimary
                              : Theme.of(context).brightness == Brightness.dark
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.primary,
                        ),
                        side: BorderSide.none,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        if (_catalog case final catalog?
            when section == 'Places' ||
                section == 'Map' ||
                query.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: RestaurantFilterButton(
              catalog: catalog,
              filters: filters,
              onChanged: (value) {
                setState(() => filters = value);
                _catalog?.watchOpeningTimes(value.openNow);
                _updateCatalogSearch();
                _trackSearchOutcome();
              },
            ),
          ),
        if (section == 'For you' || section == 'Trending') ...[
          if ((_catalog, _recommendationBookmarks)
              case (final catalog?, final bookmarks?)
              when section == 'For you' && q.isEmpty)
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              key: ValueKey(s.profileUserId),
              stream: bookmarks,
              builder: (context, snapshot) => RestaurantRecommendationShelf(
                catalog: catalog,
                cuisines: s.interests,
                followed: s.followedRestaurants,
                saved:
                    snapshot.data?.docs.map((doc) => doc.id).toSet() ??
                    const {},
                managed: s.managedBusinesses
                    .map((restaurant) => restaurant.id)
                    .toSet(),
                city: s.draft.city,
                neighborhoods: s.draft.neighborhoods,
                category: category,
                filters: filters,
                onBrowse: () => _selectSection('Places'),
              ),
            ),
          if (q.isEmpty && category == 'All') ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: ['#Pastalovers', '#SlowMornings', '#HiddenGems']
                    .map(
                      (tag) => Padding(
                        padding: const EdgeInsetsDirectional.only(end: 16),
                        child: TextButton(
                          onPressed: () {
                            _searchDebounce?.cancel();
                            search.text = tag;
                            _applySearch(tag);
                          },
                          child: Text(
                            tag,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            SectionHeading(
              section == 'Trending'
                  ? AppLocalizations.of(context).popularCommunityStories
                  : AppLocalizations.of(context).closerLook,
            ),
          ],
          if (onlineSearch) ...[
            CommunityResults<FoodPost>(
              key: ValueKey(('posts', searchKey)),
              load: (after) => remote.searchCommunity(
                viewer: viewer,
                query: q,
                kind: 'posts',
                category: category == 'All' ? null : category,
                personal: section == 'Trending',
                after: after,
                decodeRow: (row) => remote.decode(row.id, row.data()),
              ),
              id: (p) => p.id,
              builder: (rows) => PhotoGrid(rows.where(s.showsPost).toList()),
            ),
            peopleResults(),
          ] else ...[
            PhotoGrid(
              section == 'Trending'
                  ? (posts
                        .where((post) => post.authorRestaurantId == null)
                        .toList()
                      ..sort((a, b) => b.likes.compareTo(a.likes)))
                  : posts,
            ),
            if (q.isNotEmpty && people.isNotEmpty) ...[
              SectionHeading(AppLocalizations.of(context).connectionPeople),
              ...people.map((c) => creatorTile(s, c)),
            ],
          ],
        ],
        if (mapOpened)
          Visibility(
            key: const ValueKey('explore-restaurant-map'),
            visible: section == 'Map',
            maintainState: true,
            child: RestaurantMap(
              key: ValueKey(s.profileUserId),
              query: query,
              category: category,
              filters: filters,
              source: widget.mapSource ?? _mapSource,
              catalog: widget.mapSource == null ? _catalog : null,
              onBrowse: () => _selectSection('Places'),
            ),
          ),
        if (section == 'Places') ...[
          SectionHeading(AppLocalizations.of(context).dirPlaces),
          if (_catalog case final catalog?)
            BusinessPlacesList(
              query: query,
              category: category,
              filters: filters,
              catalog: catalog,
              onClear: () => _clearSearch(resetCategory: true),
            ),
          if (_catalog == null)
            EmptyState(
              AppLocalizations.of(context).ui48,
              AppLocalizations.of(context).ui86,
            ),
        ],
        if (section == 'Creators')
          if (onlineSearch)
            peopleResults()
          else if (q.isEmpty &&
              s.remotePosts != null &&
              !s.isBusinessContext &&
              s.tasteEnabled != false)
            TasteSection(
              key: ValueKey((
                s.profileUserId,
                s.accountSessionVersion,
                _tasteRefresh,
              )),
              creators: (shown) => creatorList(
                s,
                people
                    .where(
                      (c) => !shown.contains(c.id) && c.id != s.profileUserId,
                    )
                    .toList(),
                showEmpty: shown.isEmpty && s.tasteEnabled == false,
              ),
            )
          else
            creatorList(s, people),
        const SizedBox(height: 24),
      ],
    );
  }

  int _tasteRefresh = 0, _searchVersion = 0;
  Widget creatorList(
    SocialStore s,
    List<Creator> people, {
    bool showEmpty = true,
  }) {
    final l = AppLocalizations.of(context);
    if (people.isEmpty && !showEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l.connectionPeople),
        if (people.isEmpty) EmptyState(l.ui46, l.ui87),
        ...people.map((c) => creatorTile(s, c)),
      ],
    );
  }

  Widget creatorTile(SocialStore s, Creator c) => SocialActor(
    key: ValueKey(c.id),
    uid: c.id,
    name: c.name,
    handle: c.handle,
    builder: (context, actor) {
      if (actor.profileObscured) return const SizedBox.shrink();
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: actor.avatar(context, local: s.cloudSocial == null),
        title: Text(
          actor.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '@${actor.handle}',
          style: const TextStyle(fontSize: 12),
        ),
        onTap: () => actor.open(context),
        trailing: !s.canFollow(c.id)
            ? null
            : TextButton(
                onPressed: () => s.toggle(s.following, c.id),
                child: Text(
                  s.following.contains(c.id)
                      ? AppLocalizations.of(context).following
                      : AppLocalizations.of(context).follow,
                ),
              ),
      );
    },
  );
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  final _openingPosts = <String>{};
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final l = AppLocalizations.of(context);
    final list = s.activity
        .where(s.showsNotification)
        .where((a) => filter == 'All' || a['type'] == filter.toLowerCase())
        .toList();
    return IosRefreshView(
      onRefresh: s.refreshLocal,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context).completion5,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.1,
                  ),
                ),
              ),
              if (s.unread > 0)
                IconButton(
                  tooltip: AppLocalizations.of(context).ui41,
                  onPressed: s.markRead,
                  icon: BrandIcon(
                    Icons.done_all,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            AppLocalizations.of(context).completion15,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: ['All', 'Likes', 'Comments', 'Followers', 'Mentions']
                .map(
                  (v) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text(discoveryLabel(context, v)),
                      backgroundColor: Colors.transparent,
                      selected: filter == v,
                      onSelected: (_) => setState(() => filter = v),
                      selectedColor: Theme.of(context).colorScheme.primary,
                      labelStyle: TextStyle(
                        color: filter == v
                            ? Theme.of(context).colorScheme.onPrimary
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (list.isEmpty && filter == 'All')
          EmptyState(l.ui101, l.completion28, icon: Icons.favorite_border)
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              children: [
                Text(l.activityFilterEmpty, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() => filter = 'All'),
                  child: Text(l.showAllActivity),
                ),
              ],
            ),
          ),
        ...list.map(
          (a) => SocialActor(
            key: a['id'] is String ? ValueKey(a['id']) : null,
            uid: a['actorUid'] as String? ?? '',
            name: a['actorName'] as String? ?? 'Dishcrave',
            handle: a['actorHandle'] as String? ?? '',
            restaurantId: a['actorRestaurantId'] as String?,
            builder: (context, actor) => SocialActor(
              uid: '',
              name: a['targetName'] as String? ?? '',
              restaurantId:
                  a['targetRestaurantId'] as String? ??
                  (a['targetType'] == 'restaurant' &&
                          ['followers', 'reviews'].contains(a['type'])
                      ? a['targetId'] as String?
                      : null),
              builder: (context, target) => ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 4,
                ),
                leading: actor.uid.isNotEmpty || actor.isBusiness
                    ? actor.avatar(
                        context,
                        local: s.cloudSocial == null,
                        onTap: () async {
                          await s.readNotification(a);
                          if (context.mounted) {
                            await actor.open(context);
                          }
                        },
                      )
                    : const BrandIcon(Icons.check),
                title: Text(
                  a['type'] == 'likes' && a['targetType'] == 'post'
                      ? l.activityPostLike(actor.name)
                      : a['type'] == 'comments' && a['targetType'] == 'post'
                      ? a['reply'] == true
                            ? l.activityPostReply(actor.name)
                            : l.activityPostComment(actor.name)
                      : a['type'] == 'followers'
                      ? '${actor.name} ${a['targetType'] == 'restaurant' ? AppLocalizations.of(context).bizRestaurantFollower : AppLocalizations.of(context).bizNewFollower}${a['targetType'] == 'restaurant' ? ' ${target.name}' : ''}'
                      : a['type'] == 'verification'
                      ? verificationActivityLabel(
                          AppLocalizations.of(context),
                          a['status'],
                        )
                      : a['type'] == 'verification_admin'
                      ? '${AppLocalizations.of(context).emailActivityAdmin} · ${target.name}'
                      : a['type'] == 'mentions'
                      ? '${actor.name} ${AppLocalizations.of(context).bizMentionNotification} · ${target.name}'
                      : a['type'] == 'reviews'
                      ? '${actor.name} ${AppLocalizations.of(context).bizReviewNotification} · ${target.name}'
                      : a['text'] ?? '',
                ),
                subtitle: actor.handle.isEmpty && a['createdAt'] is! Timestamp
                    ? null
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (actor.handle.isNotEmpty) Text('@${actor.handle}'),
                          if (a['createdAt'] is Timestamp)
                            RelativeTime(
                              (a['createdAt'] as Timestamp).toDate(),
                            ),
                        ],
                      ),
                trailing: a['read'] == true
                    ? null
                    : BrandIcon(
                        Icons.circle,
                        color: Theme.of(context).colorScheme.tertiary,
                        size: 8,
                      ),
                onTap: () async {
                  if (a['type'] == 'verification_admin') {
                    s.readNotification(a);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const BusinessAdminScreen(),
                      ),
                    );
                    return;
                  }
                  if (a['type'] == 'verification' || a['type'] == 'reviews') {
                    s.readNotification(a);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            RestaurantBusinessProfile(id: a['targetId']),
                      ),
                    );
                    return;
                  }
                  final engagement =
                      a['targetType'] == 'post' &&
                      (a['type'] == 'likes' || a['type'] == 'comments');
                  if (!engagement &&
                      (actor.uid.isNotEmpty || actor.isBusiness)) {
                    s.readNotification(a);
                    actor.open(context);
                    return;
                  }
                  if (engagement) {
                    unawaited(s.readNotification(a));
                  } else {
                    s.markRead();
                  }
                  final id = a['post'] ?? a['targetId'];
                  if (id is! String || id.isEmpty || !_openingPosts.add(id)) {
                    return;
                  }
                  final viewer = s.profileUserId;
                  try {
                    final post = s.remotePosts == null
                        ? s.posts.where((p) => p.id == id).firstOrNull
                        : await s.remotePosts!.loadPost(id);
                    if (!context.mounted ||
                        !identical(s, SocialScope.read(context)) ||
                        s.profileUserId != viewer) {
                      return;
                    }
                    if (post == null) {
                      notice(
                        context,
                        AppLocalizations.of(context).feedPostUnavailable,
                      );
                      return;
                    }
                    openPost(context, post);
                  } catch (_) {
                    if (context.mounted &&
                        identical(s, SocialScope.read(context)) &&
                        s.profileUserId == viewer) {
                      notice(
                        context,
                        AppLocalizations.of(context).bizLoadError,
                      );
                    }
                  } finally {
                    _openingPosts.remove(id);
                  }
                },
              ),
            ),
          ),
        ),
        if (s.cloudSocial != null && s.activity.length >= s.notificationLimit)
          TextButton(
            onPressed: s.moreNotifications,
            child: Text(AppLocalizations.of(context).bizLoadMore),
          ),
      ],
    );
  }
}

class _RetainedTab extends StatefulWidget {
  const _RetainedTab({required this.child});
  final Widget child;
  @override
  State<_RetainedTab> createState() => _RetainedTabState();
}

class _RetainedTabState extends State<_RetainedTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
