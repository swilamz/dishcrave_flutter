import 'dart:math' as math;

import 'social_models.dart';
import 'social_store.dart';

/// Presentation order only. Firestore cursors and the Following timeline
/// always use the original chronological rows.
class ForYouOrder {
  List<FoodPost>? _source;
  List<FoodPost> _shown = const [];
  String? _viewer;

  void reset() {
    _source = null;
    _shown = const [];
  }

  List<FoodPost> present(List<FoodPost> source, SocialStore store) {
    if (_viewer != store.profileUserId) {
      reset();
      _viewer = store.profileUserId;
    }
    if (identical(_source, source)) return _shown;
    final remaining = {for (final post in source) post.id: post};
    final retained = [for (final old in _shown) ?remaining.remove(old.id)];
    // Never shuffle mounted cards for a reaction, edit, deletion or page trim.
    final firstExisting = source.indexWhere(
      (p) => !remaining.containsKey(p.id),
    );
    final fresh = remaining.values.toList();
    final split = firstExisting < 0 ? fresh.length : firstExisting;
    _source = source;
    if (fresh.isEmpty) return _shown = List.unmodifiable(retained);
    final score = _Affinity(store, source);
    return _shown = List.unmodifiable([
      ...score.rank(fresh.sublist(0, split)),
      ...retained,
      ...score.rank(fresh.sublist(split)),
    ]);
  }
}

class _Affinity {
  _Affinity(this.store, List<FoodPost> posts) {
    for (final interest in store.interests) {
      categories.add(interest);
      categories.addAll(_related[interest] ?? const []);
    }
    // Learn from already available reactions without new reads or tracking.
    final uid = store.profileUserId;
    for (final post in posts) {
      final state = uid == null
          ? null
          : store.postEngagement?.cachedState(post.id, uid);
      final saved = state?.saved ?? store.savedPosts.contains(post.id);
      final liked = state?.liked ?? store.liked.contains(post.id);
      if (saved || liked) {
        if (post.category != 'Other') favorites.add(post.category);
        if (saved) creators.add(_creator(post));
      }
    }
  }

  static const _related = {
    'Italian': ['Pizza', 'Pasta'],
    'American': ['Burgers'],
    'Japanese': ['Sushi'],
    'Asian': ['Sushi'],
    'Desserts': ['Dessert'],
  };
  final SocialStore store;
  final categories = <String>{}, favorites = <String>{};
  final creators = <(String?, String?)>{};

  (String?, String?) _creator(FoodPost post) => (
    post.authorRestaurantId,
    post.authorRestaurantId == null ? post.author : null,
  );

  int boost(FoodPost p) {
    final follows =
        (p.authorRestaurantId == null && store.following.contains(p.author)) ||
        store.followedRestaurants.contains(p.authorRestaurantId) ||
        store.followedRestaurants.contains(p.businessRestaurantId);
    return (categories.contains(p.category) ? 4 : 0) +
        (favorites.contains(p.category) ? 3 : 0) +
        (creators.contains(_creator(p)) ? 2 : 0) +
        (follows ? 4 : 0);
  }

  // Limit how far an older story can move. Ties favor freshness.
  Iterable<FoodPost> rank(List<FoodPost> posts) sync* {
    for (var start = 0; start < posts.length; start += 12) {
      final batch = posts.sublist(start, math.min(start + 12, posts.length));
      final scored =
          [
            for (final (i, p) in batch.indexed)
              (
                post: p,
                position: i,
                score:
                    i == 0 &&
                        (p.author == 'me' || p.author == store.profileUserId)
                    ? 20
                    : boost(p) - i,
              ),
          ]..sort(
            (a, b) => a.score == b.score
                ? a.position.compareTo(b.position)
                : b.score.compareTo(a.score),
          );
      yield* scored.map((row) => row.post);
    }
  }
}
