import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'customer_rating.dart';
import 'l10n/app_localizations.dart';

/// Uses data already present in the catalog. No per-card network requests.
class RestaurantRating extends StatelessWidget {
  const RestaurantRating(
    this.summary, {
    super.key,
    this.prominent = false,
    this.breakdown = false,
  });
  final RestaurantReviewSummary? summary;
  final bool prominent, breakdown;

  @override
  Widget build(BuildContext context) {
    final rating = summary;
    if (rating == null ||
        (breakdown && !prominent && rating.distribution == null)) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final colors = theme.colorScheme, text = theme.textTheme;
    final digits = NumberFormat.decimalPattern(l.localeName);
    final score = rating.average == null
        ? null
        : NumberFormat('0.0', l.localeName).format(rating.average);
    final tone = colors.onSurfaceVariant;
    final star = colors.tertiary;
    final buckets = rating.distribution;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: prominent ? 8 : 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: score == null
                ? l.restaurantUnrated
                : l.restaurantReviewAverage(score, rating.count),
            excludeSemantics: true,
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (score != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.star_rounded,
                        size: prominent ? 24 : 18,
                        color: star,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        score,
                        style: (prominent ? text.titleLarge : text.titleSmall)
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: colors.onSurface,
                            ),
                      ),
                    ],
                  ),
                Text(
                  score == null
                      ? l.restaurantUnrated
                      : l.restaurantRatingCount(rating.count),
                  style: (prominent ? text.bodyMedium : text.bodySmall)
                      ?.copyWith(color: tone),
                ),
              ],
            ),
          ),
          if (breakdown && rating.count > 0 && buckets != null) ...[
            const SizedBox(height: 8),
            for (int i = 4; i >= 0; i--)
              Semantics(
                label: l.restaurantRatingBucket(i + 1, buckets[i]),
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Text(digits.format(i + 1), style: text.labelMedium),
                      const SizedBox(width: 3),
                      Icon(Icons.star_rounded, color: tone, size: 14),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: buckets[i] / rating.count,
                          color: theme.brightness == Brightness.dark
                              ? colors.primaryFixedDim
                              : colors.primary,
                          backgroundColor: colors.surfaceContainerHighest,
                          minHeight: 7,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 28),
                        child: Text(
                          digits.format(buckets[i]),
                          textAlign: TextAlign.end,
                          style: text.labelMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
