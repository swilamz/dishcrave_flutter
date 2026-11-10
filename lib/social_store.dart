import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_draft.dart';
import 'profile_remote.dart';
import 'social_models.dart';
import 'data.dart';

class SocialStore extends ChangeNotifier {
  SocialStore({this.directory});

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
  List<FoodPost> get posts => [...ownPosts, ...seedPosts];
  int feedEdition = 0;
  List<FoodPost> get recommended {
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
    feedOnline = false;
    notifyListeners();
  }

  void clearAccount() {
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
      'following': following.toList(),
      'interests': interests.toList(),
      'posts': ownPosts.map((p) => p.toJson()).toList(),
      'comments': comments,
      'reviews': reviews,
      'activity': activity,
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

  Future<void> finishOnboarding() async {
    onboardingDone = true;
    replayIntro = false;
    await persist();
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
    await persist();
    notifyListeners();
  }

  void toggle(Set<String> set, String id) {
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
    comments.putIfAbsent(post.id, () => []).add(text.trim());
    notifyListeners();
    persist();
  }

  Future<bool> publish(FoodPost post) async {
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
    if (directory != null && _cloudId(userId)) {
      try {
        final remote = await directory!.load(userId);
        if (remote != null) {
          draft = remote.draft;
          profileUserId = userId;
          profileComplete = remote.profileComplete;
          profilePending = !remote.profileComplete;
          accountKind = remote.accountKind;
          if (remote.displayName.isNotEmpty) name = remote.displayName;
          if (remote.handle.isNotEmpty) handle = remote.handle;
          if (accountKind != 'business') {
            bio = draft.bio.trim().isEmpty ? bio : draft.bio.trim();
            avatar = draft.avatar;
          }
          error = null;
          await persist();
          notifyListeners();
          return;
        }
      } catch (_) {
        error =
            'Looks like we\'ve lost the connection. Your cravings aren\'t going anywhere! 🍔';
        profileUserId = userId;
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
    await _syncProfile();
    notifyListeners();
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
    final kind = draft.kind == 'business' ? 'business' : 'reviewer';
    accountKind = kind;
    if (kind == 'business') {
      name = _or(draft.businessName, draft.displayName, name);
      handle = _or(draft.businessHandle, draft.handle, handle);
      bio = draft.businessBio.trim().isEmpty ? draft.bio.trim() : draft.businessBio.trim();
      avatar = draft.logo.isNotEmpty ? draft.logo : draft.avatar;
    } else {
      name = draft.displayName.trim().isEmpty ? name : draft.displayName.trim();
      handle = draft.handle.trim().isEmpty ? handle : draft.handle.trim();
      bio = draft.bio.trim();
      avatar = draft.avatar;
      interests
        ..clear()
        ..addAll(draft.cuisines);
    }
    profileComplete = true;
    profilePending = false;
    final saved = await persist();
    if (!saved) {
      profileComplete = false;
      profilePending = true;
      accountKind = '';
      notifyListeners();
      return false;
    }
    final synced = await _syncProfile();
    if (!synced) {
      profileComplete = false;
      profilePending = true;
      accountKind = '';
      await persist();
    }
    notifyListeners();
    return synced;
  }

  Future<void> saveProfileDetails() async {
    if (profileComplete) {
      if (accountKind == 'business') {
        if (draft.businessName.trim().isNotEmpty) {
          name = draft.businessName.trim();
        }
        if (draft.businessHandle.trim().isNotEmpty) {
          handle = draft.businessHandle.trim();
        }
        bio = draft.businessBio.trim();
        if (draft.logo.isNotEmpty) avatar = draft.logo;
      } else {
        if (draft.displayName.trim().isNotEmpty) name = draft.displayName.trim();
        if (draft.handle.trim().isNotEmpty) handle = draft.handle.trim();
        bio = draft.bio.trim();
        avatar = draft.avatar;
        interests
          ..clear()
          ..addAll(draft.cuisines);
      }
    }
    await persist();
    await _syncProfile();
    notifyListeners();
  }

  void updateProfile(String n, String h, String b, String photo) {
    name = n.trim();
    handle = h.trim();
    bio = b.trim();
    avatar = photo;
    if (accountKind == 'business') {
      draft.businessName = name;
      draft.businessHandle = handle;
      draft.businessBio = bio;
      draft.logo = photo;
    } else {
      draft.displayName = name;
      draft.handle = handle;
      draft.bio = bio;
      draft.avatar = photo;
    }
    notifyListeners();
    persist().then((saved) {
      if (saved) _syncProfile();
    });
  }

  Future<bool> _syncProfile() async {
    final id = profileUserId;
    final remote = directory;
    if (remote == null || id == null || !_cloudId(id)) return true;
    try {
      await remote.save(
        userId: id,
        draft: draft,
        profileComplete: profileComplete,
        accountKind: accountKind,
        displayName: _publicName(),
        handle: _publicHandle(),
      );
      if (error != null && error!.contains('online')) error = null;
      return true;
    } catch (_) {
      error =
          'Your profile could not be saved online. Check your connection and try again.';
      notifyListeners();
      return false;
    }
  }

  bool _cloudId(String id) =>
      !id.startsWith('local-') && !id.startsWith('preview-');

  String _publicName() {
    if (accountKind == 'business' && draft.businessName.trim().isNotEmpty) {
      return draft.businessName.trim();
    }
    if (draft.displayName.trim().isNotEmpty) return draft.displayName.trim();
    return name;
  }

  String _publicHandle() {
    if (accountKind == 'business' && draft.businessHandle.trim().isNotEmpty) {
      return draft.businessHandle.trim();
    }
    if (draft.handle.trim().isNotEmpty) return draft.handle.trim();
    return handle;
  }

  void markRead() {
    for (final a in activity) {
      a['read'] = true;
    }
    notifyListeners();
    persist();
  }

  int get unread => activity.where((a) => a['read'] != true).length;
  void dismissError() {
    error = null;
    notifyListeners();
  }
}

String _or(String first, String second, String fallback) {
  if (first.trim().isNotEmpty) return first.trim();
  if (second.trim().isNotEmpty) return second.trim();
  return fallback;
}

class SocialScope extends InheritedNotifier<SocialStore> {
  const SocialScope({
    super.key,
    required SocialStore store,
    required super.child,
  }) : super(notifier: store);
  static SocialStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()!.notifier!;
}
