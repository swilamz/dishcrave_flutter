import 'package:dishcrave_flutter/restaurant_discovery_filters.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/restaurant_recommendations.dart';
import 'package:flutter_test/flutter_test.dart';

RestaurantProfileData restaurant(String id, String name, {Map<String, Object?> fields = const {}}) =>
    RestaurantProfileData(id, {'name': name, 'address': 'Alexandria branch', ...fields});

void main() {
  test('cold start uses source quality and stable ties instead of popularity', () {
    final popular = restaurant('a', 'Popular', fields: {'followerCount': 99999, 'itemRatingAverage': 5.0});
    final checked = restaurant('b', 'Verified menu', fields: {
      'menuSourceUrl': 'https://example.test/menu', 'menuVerifiedAt': '2026-11-17',
    });
    final tie = restaurant('c', 'Popular');
    final ordered = recommendRestaurants([popular, checked, tie]);
    expect(ordered.map((row) => row.restaurant.id), ['b', 'a', 'c']);
    expect(ordered.first.reason, RestaurantRecommendationReason.checked);
    expect(ordered[1].reason, isNull);
    expect(recommendRestaurants([tie, checked, popular]).map((row) => row.restaurant.id), ['b', 'a', 'c']);
  });

  test('explicit tastes, saved places and branch diversity produce truthful reasons', () {
    final first = restaurant('first', 'Table One', fields: {'brand': 'Table', 'cuisine': 'Greek / Egyptian'});
    final second = restaurant('second', 'Table Two', fields: {'brand': 'Table', 'cuisine': 'Greek'});
    final saved = restaurant('saved', 'Corner Café', fields: {'cuisine': 'French'});
    final similar = restaurant('similar', 'Le café', fields: {'cuisine': 'French'});
    final ignored = restaurant('mine', 'My café', fields: {'cuisine': 'Greek'});
    final ordered = recommendRestaurants([first, second, saved, similar, ignored],
      cuisines: {'Greek'}, saved: {'saved'}, managed: {'mine'}, limit: 4);
    expect(ordered.map((row) => row.restaurant.id), ['first', 'saved', 'similar', 'second']);
    expect(ordered.map((row) => row.reason), [RestaurantRecommendationReason.matchesTaste,
      RestaurantRecommendationReason.saved, RestaurantRecommendationReason.similar,
      RestaurantRecommendationReason.matchesTaste]);
  });

  test('availability and the user budget keep unsupported results out of the shelf', () {
    final valid = restaurant('valid', 'Open', fields: {'menuItems': [
      {'id': 'dish', 'name': 'Dish', 'priceCents': 10000, 'currency': 'EGP'},
    ]});
    final closure = restaurant('closed', 'Closed', fields: {
      'restaurantAvailability': 'permanently_closed',
      'availabilityEvidence': {'availability': 'permanently_closed', 'sourceUrl': 'https://example.test/branch', 'checkedAt': '2026-11-17'},
      'menuItems': [{'id': 'dish', 'name': 'Dish', 'priceCents': 10000, 'currency': 'EGP'}],
    });
    final unknown = restaurant('unknown', 'Unknown price');
    const RestaurantFilters budget = (cuisine: null, neighborhood: null, city: null,
      availability: null, dining: null, dietary: null, itemBudget: 12000, openNow: false);
    expect(recommendRestaurants([valid, closure, unknown], filters: budget).single.restaurant.id, 'valid');
  });
}
