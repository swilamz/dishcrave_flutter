import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'social_models.dart';
import 'data.dart';

class SocialStore extends ChangeNotifier {
  SharedPreferences? _prefs;
  bool loaded = false, onboardingDone = false, previewSession = false;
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

  Future<void> refreshFeed() async {
    feedEdition++;
    notifyListeners();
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

  Future<void> finishOnboarding() async {
    onboardingDone = true;
    await persist();
    notifyListeners();
  }

  Future<void> startPreview() async {
    previewSession = true;
    await persist();
    notifyListeners();
  }

  Future<void> signOut() async {
    previewSession = false;
    await persist();
    notifyListeners();
  }

  Future<void> resetOnboarding() async {
    onboardingDone = false;
    previewSession = false;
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
      'text': 'Your food story is saved on this device.',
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

  void updateProfile(String n, String h, String b, String photo) {
    name = n.trim();
    handle = h.trim();
    bio = b.trim();
    avatar = photo;
    notifyListeners();
    persist();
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

class SocialScope extends InheritedNotifier<SocialStore> {
  const SocialScope({
    super.key,
    required SocialStore store,
    required super.child,
  }) : super(notifier: store);
  static SocialStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()!.notifier!;
}
