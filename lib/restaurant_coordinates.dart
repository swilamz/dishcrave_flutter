/// A checked WGS84 position, independent of the map SDK.
class RestaurantCoordinates {
  const RestaurantCoordinates._(this.latitude, this.longitude);

  final double latitude, longitude;

  // The city view is a camera default and never a restaurant location.
  static const alexandria = RestaurantCoordinates._(31.2089, 29.9553);

  static RestaurantCoordinates? parse(
    Object? latitude,
    Object? longitude, {
    bool inAlexandria = false,
  }) {
    if (latitude is! num || longitude is! num) return null;
    final lat = latitude.toDouble(), lon = longitude.toDouble();
    if (!lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 85.05112878 ||
        lon.abs() > 180 ||
        (lat == 0 && lon == 0)) {
      return null;
    }
    // Both axes of a reversed Alexandria pair pass ordinary range checks.
    // This generous check applies only to listings identified as Alexandria.
    if (inAlexandria &&
        (lat < 30.7 || lat > 31.6 || lon < 29.2 || lon > 30.5)) {
      return null;
    }
    return RestaurantCoordinates._(lat, lon);
  }
}
