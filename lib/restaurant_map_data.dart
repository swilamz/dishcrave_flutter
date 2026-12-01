import 'business_place_card.dart';
import 'restaurant_coordinates.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_profile_repository.dart';

typedef RestaurantMapSnapshot = ({
  List<RestaurantProfileData> restaurants,
  bool fromCache,
});
typedef RestaurantMapSource = Stream<RestaurantMapSnapshot> Function();

class RestaurantMapPin {
  RestaurantMapPin(this.position, RestaurantProfileData restaurant)
    : restaurants = [restaurant];

  final RestaurantCoordinates position;
  final List<RestaurantProfileData> restaurants;

  bool contains(String? id) => restaurants.any((row) => row.id == id);
}

({List<RestaurantMapPin> pins, int matches}) filterRestaurantMap(
  List<RestaurantProfileData> restaurants,
  String query,
  String category, {
  RestaurantFilters filters = noRestaurantFilters,
  DateTime? now,
}) {
  final pins = <RestaurantMapPin>[];
  final ids = <String>{};
  final instant = now ?? DateTime.now();
  for (final restaurant in restaurants) {
    if (restaurant.name.isEmpty ||
        !matchesBusinessPlace(restaurant, query, category, filters: filters, now: instant) ||
        !ids.add(restaurant.id)) {
      continue;
    }
    final position = restaurant.coordinates;
    if (position == null) continue;
    // At Alexandria's latitude this groups results within roughly 10–15 m.
    // Every branch remains selectable from the shared pin.
    final nearby = pins
        .where(
          (pin) =>
              (pin.position.latitude - position.latitude).abs() <= .0001 &&
              (pin.position.longitude - position.longitude).abs() <= .0001,
        )
        .firstOrNull;
    if (nearby == null) {
      pins.add(RestaurantMapPin(position, restaurant));
    } else {
      nearby.restaurants.add(restaurant);
    }
  }
  return (pins: pins, matches: ids.length);
}
