import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';

typedef RestaurantFilters = ({
  String? cuisine,
  String? neighborhood,
  String? city,
  String? availability,
  String? dining,
  String? dietary,
  int? itemBudget,
  bool openNow,
});

const noRestaurantFilters = (
  cuisine: null,
  neighborhood: null,
  city: null,
  availability: null,
  dining: null,
  dietary: null,
  itemBudget: null,
  openNow: false,
);

const availabilityValues = [
  'operating',
  'temporarily_closed',
  'permanently_closed',
];
const diningValues = ['dine_in', 'takeaway'];
const dietaryValues = ['vegetarian', 'vegan', 'halal', 'gluten_free'];

Iterable<String> restaurantCuisines(RestaurantProfileData row) => row.cuisine
    .split(RegExp(r'[/·،,]'))
    .map((value) => value.trim())
    .where((value) => value.isNotEmpty);

final _lowestPrices = Expando<({int? cents})>();

int? lowestPublishedEgpPrice(RestaurantProfileData row) {
  if (_lowestPrices[row] case final cached?) return cached.cents;
  int? minimum;
  for (final item in restaurantItems(row)) {
    final price = item.priceCents;
    if (item.currency == 'EGP' &&
        price != null &&
        (minimum == null || price < minimum)) {
      minimum = price;
    }
  }
  _lowestPrices[row] = (cents: minimum);
  return minimum;
}

bool matchesRestaurantFilters(
  RestaurantProfileData row,
  RestaurantFilters filters,
  DateTime now,
) {
  if (filters == noRestaurantFilters) return true;
  bool same(String value, String? filter) =>
      filter == null ||
      normalizeRestaurantSearch(value) == normalizeRestaurantSearch(filter);
  if (!same(row.city, filters.city) ||
      !same(row.neighborhood, filters.neighborhood)) {
    return false;
  }
  if (filters.cuisine != null &&
      !restaurantCuisines(row)
          .any((cuisine) => same(cuisine, filters.cuisine))) {
    return false;
  }
  final availability = row.verifiedAvailability;
  if (filters.availability != null && availability != filters.availability) {
    return false;
  }
  if (filters.openNow &&
      (availability == 'temporarily_closed' ||
          availability == 'permanently_closed' ||
          row.openingSchedule?.isOpenAt(now) != true)) {
    return false;
  }
  if (filters.dining != null &&
      !row.verifiedOptions('diningEvidence').contains(filters.dining)) {
    return false;
  }
  if (filters.dietary != null &&
      !row.verifiedOptions('dietaryEvidence').contains(filters.dietary)) {
    return false;
  }
  if (filters.itemBudget case final maximum?) {
    final price = lowestPublishedEgpPrice(row);
    if (price == null || price > maximum) return false;
  }
  return true;
}
