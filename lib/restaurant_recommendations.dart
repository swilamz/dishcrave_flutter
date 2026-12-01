import 'business_place_card.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';

enum RestaurantRecommendationReason {
  matchesTaste,
  nearbyChoice,
  followed,
  saved,
  similar,
  checked,
}

typedef RestaurantRecommendation = ({
  RestaurantProfileData restaurant,
  RestaurantRecommendationReason? reason,
});

List<RestaurantRecommendation> recommendRestaurants(
  Iterable<RestaurantProfileData> restaurants, {
  Set<String> cuisines = const {},
  Set<String> saved = const {},
  Set<String> followed = const {},
  Set<String> managed = const {},
  String city = '',
  String neighborhoods = '',
  String category = 'All',
  RestaurantFilters filters = noRestaurantFilters,
  int limit = 3,
}) {
  final rows = [
    for (final row in restaurants)
      if (row.discoverable && row.name.isNotEmpty) row,
  ];
  final favorites = rows.where(
    (row) => saved.contains(row.id) || followed.contains(row.id),
  );
  Set<String> normalize(Iterable<String> parts) => parts
      .map(normalizeRestaurantSearch)
      .where((value) => value.isNotEmpty)
      .toSet();
  final liked = normalize(favorites.expand(restaurantCuisines));
  final preferences = normalize(cuisines);
  final preferredAreas = normalize(neighborhoods.split(RegExp(r'[/·،,\n]')));
  final preferredCity = normalizeRestaurantSearch(city);
  final now = DateTime.now();
  final ranked =
      <
        ({
          RestaurantProfileData restaurant,
          RestaurantRecommendationReason? reason,
          int score,
        })
      >[];
  for (final row in rows) {
    if (managed.contains(row.id) ||
        const {
          'permanently_closed',
          'temporarily_closed',
        }.contains(row.verifiedAvailability) ||
        !matchesBusinessCategory(row, category) ||
        !matchesRestaurantFilters(row, filters, now)) {
      continue;
    }
    final tags = normalize([
      ...restaurantCuisines(row),
      row.category,
      ...row.categories,
    ]);
    final taste = preferences.any(tags.contains);
    final local =
        preferredAreas.contains(normalizeRestaurantSearch(row.neighborhood)) ||
        (preferredCity.isNotEmpty &&
            normalizeRestaurantSearch(row.city) == preferredCity);
    final follows = followed.contains(row.id),
        savedPlace = saved.contains(row.id);
    final similar = !follows && !savedPlace && tags.any(liked.contains);
    final checked = row.locationConfirmed || row.menuCheckedAt != null;
    final score =
        (taste ? 36 : 0) +
        (local ? 22 : 0) +
        (follows ? 27 : 0) +
        (savedPlace ? 18 : 0) +
        (similar ? 15 : 0) +
        (row.locationConfirmed ? 8 : 0) +
        (row.menuCheckedAt != null ? 6 : 0) +
        (row.location.isNotEmpty ? 1 : 0);
    final reason = taste
        ? RestaurantRecommendationReason.matchesTaste
        : follows
        ? RestaurantRecommendationReason.followed
        : savedPlace
        ? RestaurantRecommendationReason.saved
        : local
        ? RestaurantRecommendationReason.nearbyChoice
        : similar
        ? RestaurantRecommendationReason.similar
        : checked
        ? RestaurantRecommendationReason.checked
        : null;
    ranked.add((restaurant: row, reason: reason, score: score));
  }
  ranked.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final name = normalizeRestaurantSearch(a.restaurant.name)
        .compareTo(normalizeRestaurantSearch(b.restaurant.name));
    return name == 0 ? a.restaurant.id.compareTo(b.restaurant.id) : name;
  });
  final brands = <String>{}, emitted = <String>{};
  final diverse = <RestaurantRecommendation>[],
      more = <RestaurantRecommendation>[];
  for (final row in ranked) {
    if (!emitted.add(row.restaurant.id)) continue;
    final brand = normalizeRestaurantSearch(
      row.restaurant.brand.isNotEmpty
          ? row.restaurant.brand
          : row.restaurant.postTagName,
    );
    final target = brands.add(brand) ? diverse : more;
    target.add((restaurant: row.restaurant, reason: row.reason));
  }
  return [...diverse, ...more].take(limit.clamp(0, 10)).toList(growable: false);
}
