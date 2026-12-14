import 'restaurant_rating.dart';

import 'package:flutter/material.dart';

import 'business.dart' show RestaurantBusinessProfile;
import 'l10n/app_localizations.dart';
import 'restaurant_catalog.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_logo.dart';
import 'restaurant_recommendations.dart';
import 'widgets.dart';

class RestaurantRecommendationShelf extends StatelessWidget {
  const RestaurantRecommendationShelf({
    super.key,
    required this.catalog,
    required this.cuisines,
    required this.followed,
    required this.saved,
    required this.managed,
    required this.city,
    required this.neighborhoods,
    required this.category,
    required this.filters,
    required this.onBrowse,
  });
  final RestaurantCatalog catalog;
  final Set<String> cuisines, followed, saved, managed;
  final String city, neighborhoods, category;
  final RestaurantFilters filters;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: catalog,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final suggestions = recommendRestaurants(
        catalog.rows ?? const [],
        cuisines: cuisines,
        followed: followed,
        saved: saved,
        managed: managed,
        city: city,
        neighborhoods: neighborhoods,
        category: category,
        filters: filters,
      );
      if (suggestions.isEmpty) return const SizedBox.shrink();
      final personal = suggestions.any(
        (row) =>
            row.reason != null &&
            row.reason != RestaurantRecommendationReason.checked,
      );
      final arabic = Localizations.localeOf(context).languageCode == 'ar';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            personal ? l.recommendationsForYou : l.recommendationsDiscover,
          ),
          for (final row in suggestions)
            ListTile(
              key: ValueKey('recommended-${row.restaurant.id}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 22),
              leading: RestaurantLogo(
                row.restaurant,
                size: 44,
                radius: 12,
                decodeWidth: 132,
              ),
              title: Text(
                arabic && row.restaurant.arabicName.isNotEmpty
                    ? row.restaurant.arabicName
                    : row.restaurant.name,
              ),
              subtitle: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RestaurantRating(row.restaurant.customerRating),
                  Text(switch (row.reason) {
                    RestaurantRecommendationReason.matchesTaste =>
                      l.recommendationsTaste,
                    RestaurantRecommendationReason.followed =>
                      l.recommendationsFollowed,
                    RestaurantRecommendationReason.saved =>
                      l.recommendationsSaved,
                    RestaurantRecommendationReason.nearbyChoice =>
                      l.recommendationsLocal,
                    RestaurantRecommendationReason.similar =>
                      l.recommendationsSimilar,
                    RestaurantRecommendationReason.checked =>
                      l.recommendationsChecked,
                    null => row.restaurant.category,
                  }),
                ],
              ),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      RestaurantBusinessProfile(id: row.restaurant.id),
                ),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextButton(
                onPressed: onBrowse,
                child: Text(l.mapBrowseRestaurants),
              ),
            ),
          ),
        ],
      );
    },
  );
}
