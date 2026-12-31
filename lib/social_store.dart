import 'account_device_writes.dart' show writeAccountData;
import 'food_passport.dart';

import 'dart:convert';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_draft.dart';
import 'cloud_social.dart';
import 'feed_timeline.dart';
import 'home_feed_cache.dart';
import 'firestore_posts.dart';
import 'local_media_client.dart';
import 'post_engagement.dart';
import 'profile_remote.dart';
import 'product_telemetry.dart';
import 'social_models.dart';
import 'data.dart';
import 'restaurant_profile_repository.dart';
import 'business_menu.dart';

class SocialStore extends ChangeNotifier {
  SocialStore({
    this.passportSource,
    this.directory,
    this.remotePosts,
    this.demoContent = false,
  });
  final bool demoContent;
  final PassportSource? passportSource;
  final passportBook = PassportBook();
  Future<PassportHistory> passportHistory(String uid) {
    final source =
        passportSource ??
        (remotePosts == null ? null : CloudPassportSource(remotePosts!));
    if (source != null) return source.load(uid);
    return Future.value(
      PassportHistory(
        venues: {
          for (final r in restaurants)
            'demo-${r.id}': Venue('demo-${r.id}', {
              ...demoVenue(r).values,
              'menuItems': [
                for (final m in menuFor(r.id))
                  {'id': '${m.id}', 'name': m.name},
              ],
            }),
        },
        posts: ownPosts.toList(),
        reviews: [
          for (final group in reviews.entries)
            for (final row in group.value)
              {
                ...row,
                'rid': 'demo-${group.key}',
                'itemId': row['dishId']?.toString(),
              },
        ],
      ),
    );
  }

  final FirestorePosts? remotePosts;
  StreamSubscription? _businessSubscription;
  List<RestaurantProfileData> _managedBusinesses = const [];
  List<RestaurantProfileData> get managedBusinesses => _managedBusinesses;
  String? _selectedBusinessId;
  bool businessContextLoading = false;
  bool profileResolving = false;
  int _profileSession = 0;
  int? _loadedSession;
  bool profileLoadFailed = false;
  bool handleConflict = false;
  bool get _canWriteProfile =>
      directory == null ||
      profileUserId == null ||
      !_cloudId(profileUserId!) ||
      _loadedSession == _profileSession;
  int get accountSessionVersion => _profileSession;

  bool? _tasteEnabled;
  bool? get tasteEnabled => _tasteEnabled;
  void updateTasteSetting(bool enabled) {
    if (_tasteEnabled == enabled) return;
    _tasteEnabled = enabled;
    notifyListeners();
  }

  ({String uid, int session})? _confirmedBusinessMemberships;
  Object? businessContextError;

  bool hasCurrentBusinessMemberships(String uid) =>
      uid == profileUserId &&
      !profileResolving &&
      _confirmedBusinessMemberships == (uid: uid, session: _profileSession);

  RestaurantProfileData? managedBusiness(String? id) => managedBusinesses
      .where((r) => r.id == id && r.canManage(profileUserId))
      .firstOrNull;
  RestaurantProfileData? get activeBusiness =>
      managedBusiness(_selectedBusinessId) ??
      (accountKind == 'business' && managedBusinesses.length == 1
          ? managedBusiness(managedBusinesses.single.id)
          : null);
  bool get isBusinessContext =>
      accountKind == 'business' || activeBusiness != null;
  ({String? uid, String? restaurantId, bool business}) get authorContext => (
    uid: profileUserId,
    restaurantId: activeBusiness?.id,
    business: isBusinessContext,
  );

  /// An authenticated login can manage multiple restaurants. The public
  /// identity is always the selected restaurant's live document.
  void selectBusiness(String? restaurantId) {
    if (restaurantId == null && accountKind == 'business') return;
    if (restaurantId != null &&
        !_managedBusinesses.any(
          (r) => r.id == restaurantId && r.canManage(profileUserId),
        )) {
      return;
    }
    _selectedBusinessId = restaurantId;
    notifyListeners();
  }

  void connectBusinessContext() {
    _businessSubscription?.cancel();
    _confirmedBusinessMemberships = null;
    final uid = profileUserId;
    final remote = remotePosts;
    if (uid == null || remote == null || !_cloudId(uid)) return;
    final session = _profileSession;
    businessContextLoading = true;
    businessContextError = null;
    notifyListeners();
    _businessSubscription = remote.db
        .collection('restaurants')
        .where('managerUids', arrayContains: uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (profileUserId != uid || _profileSession != session) return;
            if (snapshot.metadata.isFromCache) {
              _confirmedBusinessMemberships = null;
              _managedBusinesses = const [];
              businessContextLoading = false;
              businessContextError = StateError(
                'Restaurant permissions are offline.',
              );
              notifyListeners();
              return;
            }
            final rows =
                snapshot.docs
                    .map((doc) => RestaurantProfileData(doc.id, doc.data()))
                    .where((restaurant) => restaurant.canManage(uid))
                    .toList()
                  ..sort((a, b) => a.id.compareTo(b.id));
            _managedBusinesses = List.unmodifiable(rows);
            if (managedBusiness(_selectedBusinessId) == null) {
              _selectedBusinessId = null;
            }
            businessContextLoading = false;
            businessContextError = null;
            _confirmedBusinessMemberships = snapshot.metadata.hasPendingWrites
                ? null
                : (uid: uid, session: session);
            notifyListeners();
          },
          onError: (Object error) {
            if (profileUserId != uid || _profileSession != session) return;
            _confirmedBusinessMemberships = null;
            _managedBusinesses = const [];
            businessContextLoading = false;
            businessContextError = error;
            notifyListeners();
          },
        );
  }

  CloudSocial? get cloudSocial => remotePosts == null
      ? null
      : CloudSocial(remotePosts!.db, remotePosts!.media);
  final _socialSubscriptions = <StreamSubscription>[];
  Map<String, BlockedAccount> _blocks = const {};
  List<BlockedAccount> get blockedAccounts => List.unmodifiable(_blocks.values);
  bool blockListReady = false;
  Object? blockListError;
  bool isBlocked(String? uid) => _blocks.containsKey(uid);
  bool showsActor(String? uid, String? restaurantId) =>
      (restaurantId?.isNotEmpty ?? false) || !isBlocked(uid);
  bool showsPost(FoodPost post) =>
      showsActor(post.author, post.authorRestaurantId);
  bool showsNotification(Map<String, dynamic> row) =>
      !isBlocked(row['actorUid'] as String?);

  void _applyBlocks(Map<String, BlockedAccount> accounts) {
    if (accounts.keys.any((id) => !_blocks.containsKey(id))) {
      LocalMediaClient.shared.purgeImages(profileUserId);
      imageCache.clear();
      imageCache.clearLiveImages();
    }
    _blocks = Map.unmodifiable(accounts);
    final ids = accounts.keys.toSet();
    homeTimeline?.setBlockedAuthors(ids);
    followingTimeline?.setBlockedAuthors(ids);
    final previous = following.length;
    following.removeAll(ids);
    if (following.length != previous) _configureFollowing();
    notifyListeners();
  }

  Future<void> setBlock({
    required String viewerUid,
    required BlockedAccount target,
    required bool blocked,
  }) async {
    final api = cloudSocial, session = _profileSession;
    if (api == null || viewerUid != profileUserId) {
      throw const MediaFailure(
        'Account changed.',
        code: 'block_account_changed',
      );
    }
    await api.setBlock(viewerUid, target.id, blocked);
    if (viewerUid != profileUserId || session != _profileSession) {
      throw const MediaFailure(
        'Account changed.',
        code: 'block_account_changed',
      );
    }
    final next = Map.of(_blocks);
    if (blocked) {
      next.putIfAbsent(target.id, () => target);
    } else {
      next.remove(target.id);
    }
    _applyBlocks(next);
  }

  HomeFeedCache? _homeCache;
  late final FeedTimeline? homeTimeline = _timeline('home');
  late final FeedTimeline? followingTimeline = _timeline('following');
  FeedTimeline? _timeline(String name) {
    final remote = remotePosts;
    return remote == null
        ? null
        : FeedTimeline(
            name: name,
            watchPost: remote.watchPost,
            accessDenied: (error) =>
                error is MediaFailure &&
                (error.statusCode == 401 || error.statusCode == 403),
            onPreviewChanged: name != 'home'
                ? null
                : (rows, {required confirmed}) {
                    final cache = _homeCache;
                    if (cache != null &&
                        cache.uid == profileUserId &&
                        cache.uid == remote.media.userId) {
                      remote.media.markRecentFeedMedia([
                        for (final row in rows)
                          for (final item in row.post.attachments)
                            if (item.path.startsWith('local-media:'))
                              item.path.substring('local-media:'.length),
                      ]);
                      cache.save(rows, confirmed: confirmed);
                    }
                  },
            connectionError: (error) =>
                error is TimeoutException ||
                (error is FirebaseException &&
                    ['unavailable', 'deadline-exceeded'].contains(error.code)),
          );
  }

  Set<String>? _timelineFollowedUsers, _timelineFollowedRestaurants;
  bool _followingUsersLoaded = false, _followingRestaurantsLoaded = false;
  bool _followingRequested = false;
  Timer? _followingDeadline;
  int _socialGeneration = 0;
  StreamSubscription? _notificationsSubscription;

  bool _inFollowing(FoodPost post) =>
      following.contains(post.author) ||
      followedRestaurants.contains(post.authorRestaurantId) ||
      followedRestaurants.contains(post.businessRestaurantId);

  void _configureFollowing() {
    if (!_followingRequested ||
        !_followingUsersLoaded ||
        !_followingRestaurantsLoaded) {
      return;
    }
    _followingDeadline?.cancel();
    final timeline = followingTimeline, remote = remotePosts;
    if (timeline == null || remote == null) return;
    final users = _timelineFollowedUsers;
    final restaurants = _timelineFollowedRestaurants;
    if (users != null &&
        restaurants != null &&
        users.length == following.length &&
        users.containsAll(following) &&
        restaurants.length == followedRestaurants.length &&
        restaurants.containsAll(followedRestaurants)) {
      return;
    }
    _timelineFollowedUsers = Set.of(following);
    _timelineFollowedRestaurants = Set.of(followedRestaurants);
    unawaited(
      timeline.setSources(
        remote.followingSources(following, followedRestaurants),
        keep: _inFollowing,
      ),
    );
  }

  void activateFollowingFeed() {
    if (followingTimeline == null) return;
    _followingRequested = true;
    _configureFollowing();
    if ((_followingUsersLoaded && _followingRestaurantsLoaded) ||
        (_followingDeadline?.isActive ?? false)) {
      return;
    }
    final generation = _socialGeneration;
    _followingDeadline = Timer(const Duration(seconds: 8), () {
      if (_socialGeneration == generation) {
        followingTimeline?.sourceFailed(
          TimeoutException('Following is offline'),
        );
      }
    });
  }

  final followedRestaurants = <String>{};
  final _followPending = <String>{};
  int followerCount = 0, notificationLimit = 30, _cloudUnread = 0;
  void connectSocial() {
    for (final sub in _socialSubscriptions) {
      unawaited(sub.cancel());
    }
    _socialSubscriptions.clear();
    final generation = ++_socialGeneration;
    final api = cloudSocial, uid = profileUserId;
    if (api == null || uid == null) return;
    bool current() => _socialGeneration == generation && profileUserId == uid;
    _followingUsersLoaded = _followingRestaurantsLoaded = false;
    _followingDeadline?.cancel();
    void failed(Object failure) {
      if (!current()) return;
      error = 'Could not load social activity. Please retry.';
      notifyListeners();
    }

    void followFailed(Object failure, {required bool restaurants}) {
      if (!current()) return;
      if (restaurants) {
        _followingRestaurantsLoaded = false;
      } else {
        _followingUsersLoaded = false;
      }
      _followingDeadline?.cancel();
      _timelineFollowedUsers = _timelineFollowedRestaurants = null;
      followingTimeline?.sourceFailed(failure);
    }

    _socialSubscriptions.add(
      api
          .blockedAccounts(uid)
          .listen(
            (update) {
              if (!current() || (update.cached && blockListReady)) return;
              blockListError = null;
              blockListReady = !update.cached || update.accounts.isNotEmpty;
              _applyBlocks({
                for (final account in update.accounts) account.id: account,
              });
            },
            onError: (Object failure) {
              if (!current()) return;
              blockListError = failure;
              notifyListeners();
            },
          ),
    );
    _socialSubscriptions.add(
      api.following(uid).listen(
        (update) {
          if (!current() || update.cached) return;
          following
            ..clear()
            ..addAll(update.ids.where((id) => !isBlocked(id)));
          _followingUsersLoaded = true;
          _configureFollowing();
          notifyListeners();
        },
        onError: (Object failure) => followFailed(failure, restaurants: false),
      ),
    );
    _socialSubscriptions.add(
      api.following(uid, restaurants: true).listen((update) {
        if (!current() || update.cached) return;
        followedRestaurants
          ..clear()
          ..addAll(update.ids);
        _followingRestaurantsLoaded = true;
        _configureFollowing();
        notifyListeners();
      }, onError: (Object failure) => followFailed(failure, restaurants: true)),
    );
    _socialSubscriptions.add(
      api.followerCount(uid).listen((count) {
        if (current()) {
          followerCount = count;
          notifyListeners();
        }
      }, onError: failed),
    );
    _socialSubscriptions.add(
      api.unread(uid).listen((count) {
        if (current()) {
          _cloudUnread = count;
          notifyListeners();
        }
      }, onError: failed),
    );
    _watchNotifications();
    if (_followingRequested) activateFollowingFeed();
  }

  void _watchNotifications() {
    _notificationsSubscription?.cancel();
    final api = cloudSocial, uid = profileUserId;
    if (api == null || uid == null) return;
    final generation = _socialGeneration, limit = notificationLimit;
    bool current() =>
        generation == _socialGeneration &&
        uid == profileUserId &&
        limit == notificationLimit;
    _notificationsSubscription = api
        .notifications(uid, limit)
        .listen(
          (rows) {
            if (!current()) return;
            activity
              ..clear()
              ..addAll(rows);
            notifyListeners();
          },
          onError: (Object _) {
            if (!current()) return;
            error = 'Could not load social activity. Please retry.';
            notifyListeners();
          },
        );
  }

  void moreNotifications() {
    notificationLimit += 30;
    _watchNotifications();
  }

  Future<void> followCloud(String id, {bool restaurant = false}) async {
    final api = cloudSocial, uid = profileUserId;
    if (api == null || uid == null || (!restaurant && !canFollow(id))) return;
    if (isBusinessContext && activeBusiness == null) return;
    final generation = _profileSession;
    final key = '$generation:${restaurant ? 'restaurant' : 'user'}:$id';
    if (!_followPending.add(key)) return;
    final set = restaurant ? followedRestaurants : following,
        previous = (restaurant ? followedRestaurants : following).contains(id);
    previous ? set.remove(id) : set.add(id);
    _configureFollowing();
    notifyListeners();
    try {
      await api.follow(
        restaurant ? 'restaurant' : 'user',
        id,
        !previous,
        expectedUid: uid,
        actorRestaurantId: activeBusiness?.id,
      );
      if (restaurant && !previous) {
        ProductTelemetry.instance.log(ProductEvent.restaurantFollowed);
      }
    } catch (_) {
      if (profileUserId == uid &&
          generation == _profileSession &&
          (restaurant || !isBlocked(id))) {
        previous ? set.add(id) : set.remove(id);
        _configureFollowing();
        error = 'Could not update following. Please retry.';
      }
    } finally {
      _followPending.remove(key);
      if (profileUserId == uid && generation == _profileSession) {
        notifyListeners();
      }
    }
  }

  Future<void> readNotification(Map<String, dynamic> item) async {
    final uid = profileUserId;
    if (cloudSocial != null && uid != null && item['id'] != null) {
      try {
        await cloudSocial!.read(uid, [item['id'] as String]);
      } catch (_) {
        error = 'Could not update notification. Please retry.';
        notifyListeners();
      }
    }
  }

  String? _feedUserId;
  late final PostEngagementController? postEngagement = remotePosts == null
      ? null
      : PostEngagementController(
          FirestorePostEngagementDataSource(
            remotePosts!.db,
            remotePosts!.media,
          ),
        );
  List<FoodPost> _community = const [];
  List<FoodPost>? _discovery;
  bool _discoveryRequested = false;
  Object? _discoveryRequest;
  DateTime? _discoveryRetryAfter;
  List<FoodPost> get discoveryPosts => _discovery == null
      ? recommended
      : {
          for (final post in [..._community, ..._discovery!]) post.id: post,
          for (final post in _community) post.id: post,
        }.values.where(showsPost).take(50).toList();

  void connectDiscovery() {
    _discoveryRequested = true;
    final remote = remotePosts, uid = profileUserId, timeline = homeTimeline;
    if (remote == null ||
        uid == null ||
        timeline == null ||
        timeline.loadingInitial ||
        timeline.refreshing ||
        _discovery != null ||
        _discoveryRequest != null ||
        (_discoveryRetryAfter?.isAfter(DateTime.now()) ?? false)) {
      return;
    }
    final request = _discoveryRequest = Object();
    bool current() => profileUserId == uid && _discoveryRequest == request;
    unawaited(
      Future<void>.microtask(() async {
        if (!current()) return;
        final prefix = timeline.leadingEntries(50);
        try {
          final tail =
              prefix.length < 50 && (prefix.isEmpty || timeline.hasOlder)
              ? await remote.homeFeed.fetch(
                  FeedDirection.older,
                  prefix.lastOrNull?.cursor,
                  50 - prefix.length,
                )
              : const <FeedEntry>[];
          if (current()) {
            _discovery = [...prefix, ...tail].map((e) => e.post).toList();
            notifyListeners();
          }
        } catch (_) {
          // Continue showing the recent Home data. The next visit can retry.
          if (current()) {
            _discoveryRetryAfter = DateTime.now().add(
              const Duration(seconds: 15),
            );
          }
        } finally {
          if (current()) _discoveryRequest = null;
        }
      }),
    );
  }

  void _updateHomePreview() {
    final visible = homeTimeline!.posts;
    if (homeTimeline!.refreshing || homeTimeline!.loadingInitial) return;
    if (visible.isEmpty || !homeTimeline!.hasNewer) {
      final preview = visible.take(48).toList();
      if (!listEquals(_community, preview)) {
        _community = preview;
        notifyListeners();
      }
    }
    if (_discoveryRequested) connectDiscovery();
  }

  double uploadProgress = 0;
  void connectFeed() {
    final remote = remotePosts, uid = profileUserId;
    if (remote == null || uid == null) return;
    if (_feedUserId == uid) return;
    _feedUserId = uid;
    homeTimeline!
      ..removeListener(_updateHomePreview)
      ..addListener(_updateHomePreview);
    final prefs = _prefs;
    _homeCache = prefs != null && remote.media.userId == uid
        ? HomeFeedCache(prefs, uid, remote.media.baseUrl)
        : null;
    unawaited(
      homeTimeline!.setSources([
        remote.homeFeed,
      ], preview: _homeCache?.read() ?? const []),
    );
  }

  @override
  void dispose() {
    _profileSession++;
    _socialGeneration++;
    _businessSubscription?.cancel();
    _notificationsSubscription?.cancel();
    _followingDeadline?.cancel();
    postEngagement?.dispose();
    for (final sub in _socialSubscriptions) {
      unawaited(sub.cancel());
    }
    homeTimeline?.dispose();
    followingTimeline?.dispose();
    super.dispose();
  }

  final ProfileDirectory? directory;
  SharedPreferences? _prefs;
  bool loaded = false,
      onboardingDone = false,
      previewSession = false,
      permissionsIntroSeen = false;
  bool profileComplete = false, profilePending = false, replayIntro = false;
  bool get feedOnline =>
      homeTimeline != null &&
      !homeTimeline!.offline &&
      !homeTimeline!.loadingInitial &&
      homeTimeline!.initialError == null;
  String? profileUserId;
  String accountKind = '';
  ProfileDraft draft = ProfileDraft();
  String name = 'Food lover',
      handle = 'your.table',
      bio = 'A little curiosity. A lot of good food.',
      avatar = '';
  String? error;
  String? storyPublishErrorCode;
  final liked = <String>{},
      savedPosts = <String>{},
      following = <String>{},
      interests = <String>{};
  final savedRestaurants = <int>{};
  final ownPosts = <FoodPost>[];
  final commentTimes = <String, List<int>>{};
  final comments = <String, List<String>>{};
  final reviews = <String, List<Map<String, dynamic>>>{};
  final activity = <Map<String, dynamic>>[];
  Future<void> _pending = Future.value();
  List<FoodPost> get posts => remotePosts != null
      ? _community.where(showsPost).toList()
      : [...ownPosts, if (demoContent) ...seedPosts];
  int feedEdition = 0;
  List<FoodPost> get recommended {
    if (remotePosts != null || !demoContent) return posts;
    final trending = [...seedPosts]..sort((a, b) => b.likes.compareTo(a.likes));
    final recent = [...ownPosts, ...seedPosts.reversed];
    final result = <FoodPost>[];
    final seen = <String>{};
    for (var i = 0; i < recent.length + trending.length; i++) {
      final pool = i.isEven ? recent : trending;
      if (pool.isEmpty) continue;
      final post =
          pool[(i ~/ 2 + (i.isEven && ownPosts.isNotEmpty ? 0 : feedEdition)) %
              pool.length];
      if (seen.add(post.id)) result.add(post);
    }
    for (final p in posts) {
      if (seen.add(p.id)) result.add(p);
    }
    return result;
  }

  final _idleFeedRefresh = Future<void>.value();
  Future<void> refreshFeed({bool following = false}) {
    if (following) {
      activateFollowingFeed();
      if (!_followingUsersLoaded || !_followingRestaurantsLoaded) {
        connectSocial();
        return _idleFeedRefresh;
      }
    }
    return (following ? followingTimeline : homeTimeline)?.refresh() ??
        _idleFeedRefresh;
  }

  void clearAccount() {
    _tasteEnabled = null;
    _profileSession++;
    handleConflict = false;
    profileLoadFailed = false;
    profileResolving = false;
    _businessSubscription?.cancel();
    _businessSubscription = null;
    _confirmedBusinessMemberships = null;
    _managedBusinesses = const [];
    _selectedBusinessId = null;
    businessContextLoading = false;
    businessContextError = null;
    for (final sub in _socialSubscriptions) {
      sub.cancel();
    }
    _socialSubscriptions.clear();
    _socialGeneration++;
    _notificationsSubscription?.cancel();
    _timelineFollowedUsers = _timelineFollowedRestaurants = null;
    _followingUsersLoaded = _followingRestaurantsLoaded = false;
    _followingRequested = false;
    _followingDeadline?.cancel();
    _blocks = const {};
    blockListReady = false;
    blockListError = null;
    homeTimeline?.removeListener(_updateHomePreview);
    homeTimeline?.clear();
    followingTimeline?.clear();
    followedRestaurants.clear();
    _followPending.clear();
    followerCount = 0;
    notificationLimit = 30;
    _cloudUnread = 0;

    postEngagement?.clear();
    final owner = profileUserId, prefs = _prefs;
    if (_homeCache != null) {
      _homeCache!.clear();
    } else if (owner != null && prefs != null) {
      HomeFeedCache(prefs, owner, '').clear();
    }
    _homeCache = null;
    _feedUserId = null;
    _community = const [];
    _discovery = null;
    _discoveryRequested = false;
    _discoveryRequest = null;
    _discoveryRetryAfter = null;
    remotePosts?.clear();
    LocalMediaClient.shared.clearSession(uid: owner);
    imageCache.clear();
    imageCache.clearLiveImages();
    profileUserId = null;
    profileComplete = false;
    profilePending = false;
    accountKind = '';
    draft = ProfileDraft();
    name = 'Food lover';
    handle = 'your.table';
    bio = 'A little curiosity. A lot of good food.';
    avatar = '';
    ownPosts.clear();
    liked.clear();
    savedPosts.clear();
    following.clear();
    commentTimes.clear();
    comments.clear();
    reviews.clear();
    activity.clear();
    interests.clear();
  }

  Future<void> refreshLocal() async {
    if (remotePosts != null) {
      await refreshFeed();
      return;
    }
    await _pending;
    await _prefs?.reload();
    final fresh = SocialStore();
    await fresh.load();
    if (fresh.error != null) {
      error = fresh.error;
      fresh.dispose();
      notifyListeners();
      return;
    }
    name = fresh.name;
    handle = fresh.handle;
    bio = fresh.bio;
    avatar = fresh.avatar;
    profileComplete = fresh.profileComplete;
    profilePending = fresh.profilePending;
    profileUserId = fresh.profileUserId;
    accountKind = fresh.accountKind;
    draft = ProfileDraft.fromJson(fresh.draft.toJson());
    for (final pair in [
      (liked, fresh.liked),
      (savedPosts, fresh.savedPosts),
      (following, fresh.following),
      (interests, fresh.interests),
    ]) {
      pair.$1
        ..clear()
        ..addAll(pair.$2);
    }
    savedRestaurants
      ..clear()
      ..addAll(fresh.savedRestaurants);
    ownPosts
      ..clear()
      ..addAll(fresh.ownPosts);
    commentTimes
      ..clear()
      ..addAll(fresh.commentTimes);
    comments
      ..clear()
      ..addAll(fresh.comments);
    reviews
      ..clear()
      ..addAll(fresh.reviews);
    activity
      ..clear()
      ..addAll(fresh.activity);
    fresh.dispose();
    notifyListeners();
  }

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      onboardingDone = _prefs!.getBool('social.onboarding') ?? false;
      introductionPage = (_prefs!.getInt('social.introductionPage') ?? 0).clamp(
        0,
        3,
      );
      permissionsIntroSeen = _prefs!.getBool('permissions.introSeen') ?? false;
      previewSession = _prefs!.getBool('social.previewSession') ?? false;
      savedRestaurants.addAll(
        (_prefs!.getStringList('savedRestaurants') ?? [])
            .map(int.tryParse)
            .whereType<int>(),
      );
      final raw = _prefs!.getString('social.state');
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        name = j['name'] ?? name;
        handle = j['handle'] ?? handle;
        bio = j['bio'] ?? bio;
        avatar = j['avatar'] ?? '';
        profileComplete = j['profileComplete'] == true;
        profilePending = j['profilePending'] == true;
        profileUserId = j['profileUserId'] as String?;
        accountKind = j['accountKind'] as String? ?? '';
        if (j['draft'] is Map) {
          draft = ProfileDraft.fromJson(Map<String, dynamic>.from(j['draft']));
        }
        for (final pair in [
          (liked, 'liked'),
          (savedPosts, 'saved'),
          (following, 'following'),
          (interests, 'interests'),
        ]) {
          pair.$1.addAll(List<String>.from(j[pair.$2] ?? []));
        }
        ownPosts.addAll(
          (j['posts'] as List? ?? []).map(
            (p) => FoodPost.fromJson(Map<String, dynamic>.from(p)),
          ),
        );
        (j['commentTimes'] as Map? ?? {}).forEach(
          (k, v) => commentTimes[k] = List<int>.from(v),
        );
        (j['comments'] as Map? ?? {}).forEach(
          (k, v) => comments[k] = List<String>.from(v),
        );
        (j['reviews'] as Map? ?? {}).forEach(
          (k, v) => reviews[k] = (v as List)
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
        );
        activity.addAll(
          (j['activity'] as List? ?? []).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        );
      }
    } catch (_) {
      error =
          'Your saved data could not be loaded. Restart the app to try again.';
    }
    following.remove(profileUserId);
    following.remove('me');
    loaded = true;
    notifyListeners();
  }

  Future<bool> persist() {
    final result = Completer<bool>();
    final owner = profileUserId;
    final snapshot = jsonEncode({
      'name': name,
      'handle': handle,
      'bio': bio,
      'avatar': avatar,
      'profileComplete': profileComplete,
      'profilePending': profilePending,
      'profileUserId': profileUserId,
      'accountKind': accountKind,
      'draft': draft.toJson(),
      'liked': remotePosts == null ? liked.toList() : const [],
      'saved': remotePosts == null ? savedPosts.toList() : const [],
      'following': remotePosts == null ? following.toList() : <String>[],
      'interests': interests.toList(),
      'posts': remotePosts == null
          ? ownPosts.map((p) => p.toJson()).toList()
          : const [],
      'comments': comments,
      'commentTimes': commentTimes,
      'reviews': reviews,
      'activity': remotePosts == null ? activity : <Map<String, dynamic>>[],
    });
    final places = savedRestaurants.map((e) => e.toString()).toList();
    final onboard = onboardingDone, session = previewSession;
    _pending = _pending.then((_) async {
      try {
        final prefs = _prefs;
        if (prefs == null) throw StateError('Storage not ready');
        await writeAccountData(owner, () async {
          final results = await Future.wait([
            prefs.setString('social.state', snapshot),
            prefs.setStringList('savedRestaurants', places),
            prefs.setBool('social.onboarding', onboard),
            prefs.setBool('social.previewSession', session),
          ]);
          if (results.contains(false)) throw StateError('Storage full');
        });
        error = null;
        result.complete(true);
      } catch (_) {
        error = 'Changes could not be saved on this device. Free up space and try again.';
        notifyListeners();
        result.complete(false);
      }
    });
    return result.future;
  }

  Future<void> completePermissionsIntro() async {
    permissionsIntroSeen = true;
    await _prefs?.setBool('permissions.introSeen', true);
    notifyListeners();
  }

  int introductionPage = 0;
  Future<void> saveIntroductionPage(int value) async {
    introductionPage = value.clamp(0, 3);
    await _prefs?.setInt('social.introductionPage', introductionPage);
  }

  Future<void> finishOnboarding() async {
    onboardingDone = true;
    replayIntro = false;
    final saved = await persist();
    if (!saved) {
      onboardingDone = false;
      throw StateError('Introduction could not be saved');
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    previewSession = false;
    clearAccount();
    if (remotePosts != null) await LocalMediaClient.shared.diskCache?.idle;
    await persist();
    notifyListeners();
  }

  Future<void> resetOnboarding() async {
    onboardingDone = false;
    replayIntro = true;
    await saveIntroductionPage(0);
    await persist();
    notifyListeners();
  }

  bool canFollow(String id) =>
      id != profileUserId && id != 'me' && !isBlocked(id);
  void toggle(Set<String> set, String id) {
    if (identical(set, following) && !canFollow(id)) {
      following.remove(id);
      persist();
      notifyListeners();
      return;
    }
    if (identical(set, following) &&
        remotePosts != null &&
        !id.startsWith('demo-')) {
      followCloud(id);
      return;
    }
    set.contains(id) ? set.remove(id) : set.add(id);
    notifyListeners();
    persist();
  }

  void savePlace(int id) {
    savedRestaurants.contains(id)
        ? savedRestaurants.remove(id)
        : savedRestaurants.add(id);
    notifyListeners();
    persist();
  }

  void changeLocalComment(
    String postId,
    int index,
    String original,
    String? replacement,
  ) {
    final entries = comments[postId]!;
    if (entries[index] != original) throw StateError('Comment changed');
    if (replacement == null) {
      entries.removeAt(index);
      commentTimes[postId]?.removeAt(index);
    } else {
      entries[index] = replacement;
    }
    notifyListeners();
    persist();
  }

  void comment(FoodPost post, String text) {
    if (text.trim().isEmpty) return;
    final entries = comments.putIfAbsent(post.id, () => []);
    final times = commentTimes.putIfAbsent(
      post.id,
      () => List.filled(entries.length, 0, growable: true),
    );
    times.add(DateTime.now().millisecondsSinceEpoch);
    entries.add(text.trim());
    notifyListeners();
    persist();
  }

  bool canPublishStory(String? uid, String? restaurantId) =>
      uid == profileUserId &&
      !profileResolving &&
      (uid != null || remotePosts == null) &&
      (restaurantId == null
          ? !isBusinessContext
          : !businessContextLoading &&
                businessContextError == null &&
                managedBusiness(restaurantId) != null);

  bool _storyProductAvailable(RestaurantProfileData restaurant, String? id) {
    if (id == null) return true;
    final menu = restaurant.values['menuItems'];
    return menu is List &&
        menu.any((raw) {
          final item = BusinessMenuItem.parse(raw);
          return item?.id == id && item?.reviewStatus == 'approved';
        });
  }

  Future<bool> publish(FoodPost post, {String? expectedUid}) async {
    final uid = expectedUid ?? profileUserId;
    storyPublishErrorCode = null;
    if (!canPublishStory(uid, post.authorRestaurantId)) return false;
    final restaurant = managedBusiness(post.authorRestaurantId);
    if (restaurant != null) {
      if (post.businessRestaurantId != null || post.restaurantId != null) {
        storyPublishErrorCode = 'business_story_restaurant_mismatch';
        return false;
      }
      if (!_storyProductAvailable(restaurant, post.businessMenuItemId)) {
        storyPublishErrorCode = 'story_menu_item_unavailable';
        return false;
      }
    }
    if (remotePosts != null) {
      final session = accountSessionVersion;
      void checkSession() {
        if (session != accountSessionVersion ||
            !canPublishStory(uid, post.authorRestaurantId)) {
          throw const MediaFailure('The story’s publishing identity changed.');
        }
        final current = managedBusiness(post.authorRestaurantId);
        if (current != null &&
            !_storyProductAvailable(current, post.businessMenuItemId)) {
          throw const MediaFailure(
            'Choose an item from this restaurant menu.',
            code: 'story_menu_item_unavailable',
          );
        }
      }

      try {
        await remotePosts!.publish(
          post,
          (value) {
            if (profileUserId != uid || session != accountSessionVersion) {
              return;
            }
            uploadProgress = value;
            notifyListeners();
          },
          expectedUid: uid,
          checkSession: checkSession,
        );
        if (profileUserId != uid || session != accountSessionVersion) {
          return false;
        }
        error = null;
        return true;
      } catch (failure) {
        if (profileUserId != uid || session != accountSessionVersion) {
          return false;
        }
        storyPublishErrorCode = failure is MediaFailure ? failure.code : null;
        error = failure is MediaFailure
            ? failure.message
            : "Could not publish. Your draft is preserved; please retry.";
        notifyListeners();
        return false;
      }
    }
    ownPosts.insert(0, post);
    activity.insert(0, {
      'type': 'published',
      'text': 'Your food story is saved on this phone. It is not on the community feed yet.',
      'post': post.id,
      'read': false,
    });
    final saved = await persist();
    if (!saved) {
      ownPosts.remove(post);
      activity.removeWhere((a) => a['post'] == post.id);
    }
    notifyListeners();
    return saved;
  }

  void review(int id, String text, int rating, {int? dishId, double? paid}) {
    if (dishId != null && !menuFor(id).any((m) => m.id == dishId)) {
      throw ArgumentError('This meal belongs to a different restaurant.');
    }
    reviews.putIfAbsent('$id', () => []).insert(0, {
      'text': text.trim(),
      'createdAt': DateTime.now().toIso8601String(),
      'dishId': dishId,
      'paid': paid,
      'currency': 'EGP',
      'restaurantId': id,
      'uid': profileUserId,
      'rating': rating,
      'name': name,
    });
    notifyListeners();
    persist();
  }

  bool handleTaken(String value, {String? ignore}) =>
      isHandleTaken(value, ignore: ignore);

  Future<void> beginProfile({
    required String userId,
    required String suggestedName,
    String? email,
    String provider = 'email',
  }) async {
    final switching = profileUserId != null && profileUserId != userId;
    if (switching) clearAccount();
    profileUserId = userId;
    final session = ++_profileSession;
    bool current() => _profileSession == session && profileUserId == userId;
    handleConflict = false;
    profileLoadFailed = false;
    profileResolving = true;
    notifyListeners();
    try {
      following.remove(userId);
      following.remove('me');
      // Migrate only this persisted account's real UID relationships. Demo IDs
      // are deliberately kept out of Firestore; the server validates all targets.
      final migrationKey = 'social.pendingFollowMigration.$userId';
      final legacyFollows =
          {...following, ...?_prefs?.getStringList(migrationKey)}
              .where(
                (id) =>
                    id.length >= 20 && !id.startsWith('demo-') && id != userId,
              )
              .toList();
      if (cloudSocial != null &&
          _prefs?.getBool('social.followMigration.$userId') != true) {
        // Retain the source queue before the live listener replaces local follows.
        await writeAccountData(userId, () async {
          await _prefs?.setStringList(migrationKey, legacyFollows);
        });
        final retry = <String>[];
        for (final target in legacyFollows) {
          if (!current()) return;
          try {
            await cloudSocial!.follow(
              'user',
              target,
              true,
              expectedUid: userId,
            );
          } on MediaFailure catch (failure) {
            if (failure.message !=
                    'This account or restaurant is unavailable.' &&
                failure.message != 'This account is no longer available.') {
              retry.add(target);
            }
          } catch (_) {
            retry.add(target);
          }
        }
        await writeAccountData(userId, () async {
          await _prefs?.setStringList(migrationKey, retry);
        });
        if (retry.isEmpty) {
          await writeAccountData(userId, () async {
            await _prefs?.setBool('social.followMigration.$userId', true);
          });
        }
      }
      if (!current()) return;
      if (directory != null && _cloudId(userId)) {
        try {
          final remote = await directory!.load(userId);
          if (!current()) return;
          _loadedSession = session;
          if (remote == null && profileComplete && profileUserId == userId) {
            // Carry this account's completed local profile into the intended
            // Firestore backend instead of discarding onboarding work.
            final synced = await _syncProfile();
            if (!current()) return;
            if (synced) {
              profilePending = false;
              notifyListeners();
              return;
            }
            return;
          }
          if (remote != null) {
            draft = remote.draft;
            profileUserId = userId;
            following.remove(userId);
            following.remove('me');
            profileComplete = remote.profileComplete;
            profilePending = !remote.profileComplete;
            accountKind = remote.accountKind;
            if (remote.displayName.isNotEmpty) name = remote.displayName;
            if (remote.handle.isNotEmpty) handle = remote.handle;
            if (accountKind != 'business') {
              bio = draft.bio.trim().isEmpty ? bio : draft.bio.trim();
              avatar = draft.avatar;
            } else {
              bio = '';
              avatar = '';
              handle = '';
              if (draft.displayName.trim().isNotEmpty) {
                name = draft.displayName.trim();
              }
            }
            error = null;
            await persist();
            notifyListeners();
            return;
          }
        } catch (failure) {
          if (!current()) return;
          _loadedSession = null;
          profileLoadFailed = true;
          error = switch (failure) {
            ProfileApiException e => e.message,
            StateError e => e.message,
            _ => "Looks like we've lost the connection. Your cravings aren't going anywhere! 🍔",
          };
          return;
        }
      }
      if (directory == null && profileComplete && profileUserId == userId) {
        profilePending = false;
        notifyListeners();
        return;
      }
      final resume = profilePending && profileUserId == userId;
      profileUserId = userId;
      following.remove(userId);
      following.remove('me');
      profilePending = true;
      if (!resume) draft = ProfileDraft();
      draft.provider = provider;
      if ((email ?? '').isNotEmpty) draft.email = email!.trim();
      if (draft.displayName.isEmpty && suggestedName.trim().isNotEmpty) {
        draft.displayName = suggestedName.trim();
      }
      if (draft.handle.isEmpty) {
        final ideas = suggestHandles(draft.displayName, taken: handleTaken);
        if (ideas.isNotEmpty) draft.handle = ideas.first;
      }
      await persist();
      if (!current()) return;
      await _syncProfile();
    } finally {
      if (current()) {
        profileResolving = false;
        if (!profileLoadFailed) {
          connectFeed();
          connectSocial();
          connectBusinessContext();
        }
        notifyListeners();
      }
    }
  }

  Future<void> enterProviderDemo(String provider) async {
    final normalized = provider.toLowerCase();
    if (!profileComplete) {
      profilePending = true;
      profileUserId ??= 'preview-$normalized';
      if (draft.provider != normalized && draft.displayName.isEmpty) {
        draft = ProfileDraft();
      }
      draft.provider = normalized;
      draft.email = '';
    }
    await persist();
    notifyListeners();
  }

  Future<bool> saveDraft() async {
    if (!_canWriteProfile) return false;
    final session = _profileSession;
    final saved = await persist();
    if (!saved || session != _profileSession) return false;
    return _syncProfile();
  }

  Future<bool> finishProfile() async {
    if (!_canWriteProfile) return false;
    final session = _profileSession;
    if (draft.flowVersion >= 2 && !draft.permissionsReviewed) {
      error = 'Review device access before completing your profile.';
      notifyListeners();
      return false;
    }
    final kind = accountKind == 'business' || draft.kind == 'business'
        ? 'business'
        : 'reviewer';
    final nextName = draft.displayName.trim().isEmpty
        ? name
        : draft.displayName.trim();
    final nextHandle = kind == 'business'
        ? ''
        : (draft.handle.trim().isEmpty ? handle : draft.handle.trim());
    profilePending = true;
    final saved = await persist();
    if (!saved) {
      notifyListeners();
      return false;
    }
    if (session != _profileSession) return false;
    final synced = await _syncProfile(
      markComplete: true,
      accountKind: kind,
      displayName: nextName,
      handle: nextHandle,
    );
    if (session != _profileSession) return false;
    if (!synced) {
      profileComplete = false;
      profilePending = true;
      notifyListeners();
      return false;
    }
    accountKind = kind;
    name = nextName;
    handle = nextHandle;
    bio = kind == 'business' ? '' : draft.bio.trim();
    avatar = kind == 'business' ? '' : draft.avatar;
    if (kind != 'business') {
      interests
        ..clear()
        ..addAll(draft.cuisines);
    }
    profileComplete = true;
    profilePending = false;
    error = null;
    final committed = await persist();
    if (!committed) {
      profileComplete = false;
      profilePending = true;
      notifyListeners();
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<void> saveProfileDetails() async {
    if (!_canWriteProfile) return;
    final session = _profileSession;
    if (profileComplete && accountKind != 'business') {
      if (draft.displayName.trim().isNotEmpty) {
        name = draft.displayName.trim();
      }
      if (draft.handle.trim().isNotEmpty) handle = draft.handle.trim();
      bio = draft.bio.trim();
      avatar = draft.avatar;
      interests
        ..clear()
        ..addAll(draft.cuisines);
    }
    await persist();
    if (session != _profileSession) return;
    await _syncProfile();
    notifyListeners();
  }

  Future<bool> updateProfile(String n, String h, String b, String photo) async {
    if (!_canWriteProfile) return false;
    final session = _profileSession;
    if (isBusinessContext) return false;
    error = null;
    final proposed = ProfileDraft.fromJson(draft.toJson())
      ..displayName = n.trim()
      ..handle = h.trim()
      ..bio = b.trim()
      ..avatar = photo;
    if (directory != null &&
        !await _syncProfile(
          proposed: proposed,
          displayName: n.trim(),
          handle: h.trim(),
        )) {
      if (session == _profileSession) notifyListeners();
      return false;
    }
    if (session != _profileSession) return false;
    draft = proposed;
    name = proposed.displayName;
    handle = proposed.handle;
    bio = proposed.bio;
    avatar = proposed.avatar;
    notifyListeners();
    return persist();
  }

  Future<bool> _syncProfile({
    ProfileDraft? proposed,
    bool markComplete = false,
    String? accountKind,
    String? displayName,
    String? handle,
  }) async {
    final id = profileUserId;
    final remote = directory;
    if (remote == null || id == null || !_cloudId(id)) return true;
    if (!_canWriteProfile) return false;
    final session = _profileSession;
    handleConflict = false;
    final kind = accountKind ?? this.accountKind;
    try {
      await remote.save(
        userId: id,
        draft: proposed ?? draft,
        profileComplete: markComplete || profileComplete,
        accountKind: kind,
        displayName:
            displayName ??
            (draft.displayName.trim().isEmpty
                ? name
                : draft.displayName.trim()),
        handle: kind == 'business'
            ? ''
            : handle ??
                  (draft.handle.trim().isEmpty
                      ? this.handle
                      : draft.handle.trim()),
      );
      if (profileUserId != id || session != _profileSession) return false;
      avatar = kind == 'business' ? '' : draft.avatar;
      return true;
    } on ProfileApiException catch (failure) {
      if (session != _profileSession) return false;
      handleConflict = failure.statusCode == 409;
      error = failure.message;
      return false;
    } on StateError catch (failure) {
      error = failure.message;
      return false;
    } catch (_) {
      error = 'Your profile could not be saved online. Check your connection and try again.';
      return false;
    }
  }

  bool _cloudId(String id) =>
      !id.startsWith('local-') && !id.startsWith('preview-');

  void markRead() {
    if (cloudSocial != null && profileUserId != null) {
      final uid = profileUserId!;
      cloudSocial!.readAll(uid).catchError((Object _) {
        if (profileUserId == uid) {
          error = 'Could not update notifications.';
          notifyListeners();
        }
      });
      return;
    }
    for (final a in activity) {
      a['read'] = true;
    }
    notifyListeners();
    persist();
  }

  int get unread => cloudSocial == null
      ? activity.where((a) => a['read'] != true).length
      : _cloudUnread;
  void dismissError() {
    error = null;
    notifyListeners();
  }
}

class SocialScope extends InheritedNotifier<SocialStore> {
  const SocialScope({
    super.key,
    required SocialStore store,
    required super.child,
  }) : super(notifier: store);
  static SocialStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()!.notifier!;
  static SocialStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SocialScope>()!.notifier!;
  static SocialStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()?.notifier;
}
