import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_draft.dart';
import 'cloud_social.dart';
import 'firestore_posts.dart';
import 'local_media_client.dart';
import 'profile_remote.dart';
import 'social_models.dart';
import 'data.dart';
import 'restaurant_profile_repository.dart';

class SocialStore extends ChangeNotifier {
  SocialStore({this.directory, this.remotePosts, this.demoContent = false});
  final bool demoContent;

  final FirestorePosts? remotePosts;
  StreamSubscription? _businessSubscription;
  List<RestaurantProfileData> _managedBusinesses = const [];
  List<RestaurantProfileData> get managedBusinesses => _managedBusinesses;
  String? _selectedBusinessId;
  bool businessContextLoading = false;
  bool profileResolving = false;
  int _profileSession = 0;
  Object? businessContextError;

  RestaurantProfileData? get activeBusiness => _managedBusinesses
      .where((r) => r.id == _selectedBusinessId && r.canManage(profileUserId))
      .firstOrNull;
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

  void _selectDefaultBusiness() {
    if (activeBusiness == null) {
      _selectedBusinessId = accountKind == 'business'
          ? _managedBusinesses.firstOrNull?.id
          : null;
    }
  }

  void connectBusinessContext() {
    _businessSubscription?.cancel();
    final uid = profileUserId;
    final remote = remotePosts;
    if (uid == null || remote == null || !_cloudId(uid)) return;
    businessContextLoading = true;
    businessContextError = null;
    notifyListeners();
    _businessSubscription = remote.db
        .collection('restaurants')
        .where('managerUids', arrayContains: uid)
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (profileUserId != uid) return;
            if (snapshot.metadata.isFromCache) {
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
            _selectDefaultBusiness();
            businessContextLoading = false;
            businessContextError = null;
            notifyListeners();
          },
          onError: (Object error) {
            if (profileUserId != uid) return;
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
  final _followingSubscriptions = <StreamSubscription>[];
  final _followingPosts = <String, Map<String, FoodPost>>{};
  final _followingErrors = <String>{};
  bool get followingFeedHasError => _followingErrors.isNotEmpty;
  List<FoodPost> get followingFeed {
    final combined = <String, FoodPost>{
      for (final group in _followingPosts.values) ...group,
    };
    final result = combined.values.toList()
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );
    return result.take(50).toList();
  }

  void watchFollowingFeed() {
    for (final sub in _followingSubscriptions) {
      sub.cancel();
    }
    _followingSubscriptions.clear();
    _followingPosts.clear();
    _followingErrors.clear();
    final remote = remotePosts, uid = profileUserId;
    if (remote == null || uid == null) return;
    for (final entry in {
      'authorUid': following.toList(),
      'authorRestaurantId': followedRestaurants.toList(),
      'businessRestaurantId': followedRestaurants.toList(),
    }.entries) {
      for (var start = 0; start < entry.value.length; start += 30) {
        final values = entry.value.skip(start).take(30).toList(),
            key = '${entry.key}:$start';
        _followingSubscriptions.add(
          remote.db
              .collection('posts')
              .where(entry.key, whereIn: values)
              .orderBy('createdAt', descending: true)
              .limit(30)
              .snapshots()
              .listen(
                (snapshot) {
                  if (profileUserId != uid) return;
                  _followingErrors.remove(key);
                  _followingPosts[key] = {
                    for (final d in snapshot.docs)
                      d.id: remote.decode(d.id, d.data()),
                  };
                  notifyListeners();
                },
                onError: (Object _) {
                  if (profileUserId == uid) {
                    _followingErrors.add(key);
                    notifyListeners();
                  }
                },
              ),
        );
      }
    }
  }

  final followedRestaurants = <String>{};
  final _followPending = <String>{};
  int followerCount = 0, notificationLimit = 30, _cloudUnread = 0;
  void connectSocial() {
    for (final sub in _socialSubscriptions) {
      sub.cancel();
    }
    _socialSubscriptions.clear();
    final api = cloudSocial, uid = profileUserId;
    if (api == null || uid == null) return;
    void failed(Object _) {
      if (profileUserId == uid) {
        error = 'Could not load social activity. Please retry.';
        notifyListeners();
      }
    }

    _socialSubscriptions.add(
      api.following(uid).listen((ids) {
        if (profileUserId != uid) return;
        following
          ..clear()
          ..addAll(ids);
        watchFollowingFeed();
        notifyListeners();
      }, onError: failed),
    );
    _socialSubscriptions.add(
      api.following(uid, restaurants: true).listen((ids) {
        if (profileUserId != uid) return;
        followedRestaurants
          ..clear()
          ..addAll(ids);
        watchFollowingFeed();
        notifyListeners();
      }, onError: failed),
    );
    _socialSubscriptions.add(
      api.followerCount(uid).listen((count) {
        if (profileUserId == uid) {
          followerCount = count;
          notifyListeners();
        }
      }, onError: failed),
    );
    _socialSubscriptions.add(
      api.unread(uid).listen((count) {
        if (profileUserId == uid) {
          _cloudUnread = count;
          notifyListeners();
        }
      }, onError: failed),
    );
    _socialSubscriptions.add(
      api.notifications(uid, notificationLimit).listen((rows) {
        if (profileUserId != uid) return;
        activity
          ..clear()
          ..addAll(rows);
        notifyListeners();
      }, onError: failed),
    );
  }

  void moreNotifications() {
    notificationLimit += 30;
    connectSocial();
  }

  Future<void> followCloud(String id, {bool restaurant = false}) async {
    final api = cloudSocial, uid = profileUserId;
    if (api == null || uid == null || (!restaurant && !canFollow(id))) return;
    if (isBusinessContext && activeBusiness == null) return;
    final key = '${restaurant ? 'restaurant' : 'user'}:$id';
    if (!_followPending.add(key)) return;
    final set = restaurant ? followedRestaurants : following,
        previous = (restaurant ? followedRestaurants : following).contains(id);
    previous ? set.remove(id) : set.add(id);
    notifyListeners();
    try {
      await api.follow(
        restaurant ? 'restaurant' : 'user',
        id,
        !previous,
        expectedUid: uid,
        actorRestaurantId: activeBusiness?.id,
      );
    } catch (_) {
      if (profileUserId == uid) {
        previous ? set.add(id) : set.remove(id);
        error = 'Could not update following. Please retry.';
      }
    } finally {
      _followPending.remove(key);
      notifyListeners();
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

  StreamSubscription<List<FoodPost>>? _feedSubscription;
  StreamSubscription? _interactionsSubscription, _savesSubscription;
  final onlineLikeCounts = <String, int>{};
  final _community = <FoodPost>[];
  double uploadProgress = 0;
  void connectFeed() {
    _feedSubscription?.cancel();
    if (remotePosts == null) return;
    final uid = profileUserId;
    _interactionsSubscription?.cancel();
    _savesSubscription?.cancel();
    if (uid != null) {
      _interactionsSubscription = remotePosts!.interactions().listen(
        (rows) {
          if (uid != profileUserId) return;
          onlineLikeCounts.clear();
          liked.clear();
          comments.clear();
          for (final row in rows) {
            final post = row['postId'] as String;
            if (row['kind'] == 'like') {
              onlineLikeCounts[post] = (onlineLikeCounts[post] ?? 0) + 1;
              if (row['uid'] == uid) liked.add(post);
            } else {
              comments.putIfAbsent(post, () => []).add(row['text'] as String);
            }
          }
          notifyListeners();
        },
        onError: (Object _) {
          error = 'Could not load post interactions.';
          notifyListeners();
        },
      );
      _savesSubscription = remotePosts!
          .saves(uid)
          .listen(
            (ids) {
              if (uid != profileUserId) return;
              savedPosts
                ..clear()
                ..addAll(ids);
              notifyListeners();
            },
            onError: (Object _) {
              error = 'Could not load saved posts.';
              notifyListeners();
            },
          );
    }
    _feedSubscription = remotePosts!.watch().listen(
      (posts) {
        if (uid != profileUserId) return;
        _community
          ..clear()
          ..addAll(posts);
        ownPosts
          ..clear()
          ..addAll(posts.where((p) => p.author == uid));
        feedOnline = true;
        notifyListeners();
      },
      onError: (Object failure) {
        feedOnline = false;
        error = "Community posts could not be loaded. Check your connection and retry.";
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _profileSession++;
    _businessSubscription?.cancel();
    _feedSubscription?.cancel();
    _interactionsSubscription?.cancel();
    _savesSubscription?.cancel();
    for (final sub in _socialSubscriptions) {
      sub.cancel();
    }
    for (final sub in _followingSubscriptions) {
      sub.cancel();
    }
    super.dispose();
  }

  final ProfileDirectory? directory;
  SharedPreferences? _prefs;
  bool loaded = false,
      onboardingDone = false,
      previewSession = false,
      permissionsIntroSeen = false;
  bool profileComplete = false, profilePending = false, replayIntro = false;
  bool feedOnline = false;
  String? profileUserId;
  String accountKind = '';
  ProfileDraft draft = ProfileDraft();
  String name = 'Food lover',
      handle = 'your.table',
      bio = 'A little curiosity. A lot of good food.',
      avatar = '';
  String? error;
  final liked = <String>{},
      savedPosts = <String>{},
      following = <String>{},
      interests = <String>{};
  final savedRestaurants = <int>{};
  final ownPosts = <FoodPost>[];
  final comments = <String, List<String>>{};
  final reviews = <String, List<Map<String, dynamic>>>{};
  final activity = <Map<String, dynamic>>[];
  Future<void> _pending = Future.value();
  List<FoodPost> get posts => remotePosts != null
      ? [..._community]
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

  Future<void>? _refreshingFeed;

  /// The community feed has no live endpoint yet, so this does not reshuffle
  /// the on-device sample stories or present them as newly fetched posts.
  Future<void> refreshFeed() {
    return _refreshingFeed ??= _refreshFeedBody().whenComplete(
      () => _refreshingFeed = null,
    );
  }

  Future<void> _refreshFeedBody() async {
    if (remotePosts != null) {
      try {
        await remotePosts!.refresh();
        feedOnline = true;
      } catch (_) {
        error = "Could not refresh community posts.";
        feedOnline = false;
      }
    } else {
      feedOnline = false;
    }
    notifyListeners();
  }

  void clearAccount() {
    _profileSession++;
    profileResolving = false;
    _businessSubscription?.cancel();
    _businessSubscription = null;
    _managedBusinesses = const [];
    _selectedBusinessId = null;
    businessContextLoading = false;
    businessContextError = null;
    for (final sub in _socialSubscriptions) {
      sub.cancel();
    }
    _socialSubscriptions.clear();
    for (final sub in _followingSubscriptions) {
      sub.cancel();
    }
    _followingSubscriptions.clear();
    _followingPosts.clear();
    _followingErrors.clear();
    followedRestaurants.clear();
    _followPending.clear();
    followerCount = 0;
    notificationLimit = 30;
    _cloudUnread = 0;

    _interactionsSubscription?.cancel();
    _savesSubscription?.cancel();
    onlineLikeCounts.clear();
    _feedSubscription?.cancel();
    _community.clear();
    remotePosts?.clear();
    LocalMediaClient.shared.clearCache();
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
      'liked': liked.toList(),
      'saved': savedPosts.toList(),
      'following': remotePosts == null ? following.toList() : <String>[],
      'interests': interests.toList(),
      'posts': ownPosts.map((p) => p.toJson()).toList(),
      'comments': comments,
      'reviews': reviews,
      'activity': remotePosts == null ? activity : <Map<String, dynamic>>[],
    });
    final places = savedRestaurants.map((e) => e.toString()).toList();
    final onboard = onboardingDone, session = previewSession;
    _pending = _pending.then((_) async {
      try {
        final prefs = _prefs;
        if (prefs == null) throw StateError('Storage not ready');
        final results = await Future.wait([
          prefs.setString('social.state', snapshot),
          prefs.setStringList('savedRestaurants', places),
          prefs.setBool('social.onboarding', onboard),
          prefs.setBool('social.previewSession', session),
        ]);
        if (results.contains(false)) throw StateError('Storage full');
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

  bool canFollow(String id) => id != profileUserId && id != 'me';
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
    if (remotePosts != null &&
        !id.startsWith('demo-') &&
        (identical(set, liked) || identical(set, savedPosts))) {
      final selected = !set.contains(id);
      final operation = identical(set, liked)
          ? remotePosts!.like(id, selected)
          : remotePosts!.save(id, selected);
      operation.catchError((Object _) {
        error = 'Could not save that interaction. Please retry.';
        notifyListeners();
      });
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

  void comment(FoodPost post, String text) {
    if (text.trim().isEmpty) return;
    if (remotePosts != null) {
      remotePosts!.comment(post.id, text).catchError((Object _) {
        error = 'Could not send the comment. Please retry.';
        notifyListeners();
      });
      return;
    }
    comments.putIfAbsent(post.id, () => []).add(text.trim());
    notifyListeners();
    persist();
  }

  Future<bool> publish(FoodPost post) async {
    if (remotePosts != null) {
      if (post.authorRestaurantId != activeBusiness?.id ||
          (isBusinessContext && activeBusiness == null)) {
        error = 'Select an approved business before publishing.';
        notifyListeners();
        return false;
      }
      try {
        await remotePosts!.publish(post, (value) {
          uploadProgress = value;
          notifyListeners();
        });
        error = null;
        return true;
      } catch (failure) {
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
        await _prefs?.setStringList(migrationKey, legacyFollows);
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
        await _prefs?.setStringList(migrationKey, retry);
        if (retry.isEmpty) {
          await _prefs?.setBool('social.followMigration.$userId', true);
        }
      }
      if (!current()) return;
      if (directory != null && _cloudId(userId)) {
        try {
          final remote = await directory!.load(userId);
          if (!current()) return;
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
            _selectDefaultBusiness();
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
        } on ProfileApiException catch (failure) {
          if (!current()) return;
          error = failure.message;
          profileUserId = userId;
          following.remove(userId);
          following.remove('me');
          profileComplete = false;
          profilePending = true;
          notifyListeners();
          return;
        } on StateError catch (failure) {
          if (!current()) return;
          error = failure.message;
          profileUserId = userId;
          following.remove(userId);
          following.remove('me');
          profileComplete = false;
          profilePending = true;
          notifyListeners();
          return;
        } catch (_) {
          if (!current()) return;
          error = 'Looks like we\'ve lost the connection. Your cravings aren\'t going anywhere! 🍔';
          profileUserId = userId;
          following.remove(userId);
          following.remove('me');
          profileComplete = false;
          profilePending = true;
          notifyListeners();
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
        connectFeed();
        connectSocial();
        connectBusinessContext();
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
    final saved = await persist();
    if (!saved) return false;
    return _syncProfile();
  }

  Future<bool> finishProfile() async {
    if (draft.flowVersion >= 2 && !draft.permissionsReviewed) {
      error = 'Review device access before completing your profile.';
      notifyListeners();
      return false;
    }
    final kind = draft.kind == 'business' ? 'business' : 'reviewer';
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
    final synced = await _syncProfile(
      markComplete: true,
      accountKind: kind,
      displayName: nextName,
      handle: nextHandle,
    );
    if (!synced) {
      profileComplete = false;
      profilePending = true;
      notifyListeners();
      return false;
    }
    accountKind = kind;
    _selectDefaultBusiness();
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
      accountKind = '';
      notifyListeners();
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<void> saveProfileDetails() async {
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
    await _syncProfile();
    notifyListeners();
  }

  Future<bool> updateProfile(String n, String h, String b, String photo) async {
    if (isBusinessContext) return false;
    error = null;
    name = n.trim();
    handle = h.trim();
    bio = b.trim();
    avatar = photo;
    draft.displayName = name;
    draft.handle = handle;
    draft.bio = bio;
    draft.avatar = photo;
    notifyListeners();
    if (!await persist()) return false;
    final saved = await _syncProfile();
    if (saved) await persist();
    notifyListeners();
    return saved;
  }

  Future<bool> _syncProfile({
    bool markComplete = false,
    String? accountKind,
    String? displayName,
    String? handle,
  }) async {
    final id = profileUserId;
    final remote = directory;
    if (remote == null || id == null || !_cloudId(id)) return true;
    final kind =
        accountKind ??
        (this.accountKind.isEmpty && draft.kind == 'business'
            ? 'business'
            : this.accountKind);
    try {
      await remote.save(
        userId: id,
        draft: draft,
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
      if (profileUserId != id) return false;
      avatar = kind == 'business' ? '' : draft.avatar;
      return true;
    } on ProfileApiException catch (failure) {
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
  static SocialStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()?.notifier;
}
