/// Customer totals. Buckets run from one to five stars, never dish ratings.
class RestaurantReviewSummary {
  const RestaurantReviewSummary._(this.count, this.average, this.distribution);
  final int count;
  final double? average;
  final List<int>? distribution;

  static RestaurantReviewSummary? parse(Object? raw) {
    if (raw is! Map) return null;
    final count = raw['count'],
        average = raw['average'],
        buckets = raw['distribution'];
    if (count is! int || count < 0) return null;
    if (count == 0
        ? average != null
        : average is! num || !average.isFinite || average < 1 || average > 5) {
      return null;
    }
    if (buckets != null) {
      if (buckets is! List || buckets.length != 5) return null;
      var total = 0, sum = 0;
      for (final (i, n) in buckets.indexed) {
        if (n is! int || n < 0) return null;
        total += n;
        sum += (i + 1) * n;
      }
      if (total != count ||
          (count > 0 && (sum / count - average).abs() > 1e-9)) {
        return null;
      }
    }
    return RestaurantReviewSummary._(
      count,
      (average as num?)?.toDouble(),
      buckets == null ? null : List<int>.unmodifiable(buckets as List),
    );
  }
}
