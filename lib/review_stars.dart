import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'restaurant_review_details.dart';

class ReviewStars extends StatelessWidget {
  const ReviewStars({
    super.key,
    required this.value,
    required this.onChanged,
    this.aspect,
  });
  final int? value;
  final ValueChanged<int>? onChanged;
  final String? aspect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    return SizedBox(
      width: aspect == null ? 260 : 220,
      child: Row(
        children: [
          for (int n = 1; n <= 5; n++)
            Expanded(
              child: IconButton(
                key: ValueKey('rating-${aspect ?? "overall"}-$n'),
                tooltip: aspect == null
                    ? l.guestRating(n)
                    : '${restaurantReviewAspectLabel(l, aspect!)} · ${l.guestRating(n)}${n == value ? ' · ${l.reviewNoScore}' : ''}',
                isSelected: value == n,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minHeight: 44),
                onPressed: onChanged == null ? null : () => onChanged!(n),
                icon: AnimatedScale(
                  duration: duration,
                  curve: Curves.easeOut,
                  scale: n <= (value ?? 0) ? 1 : .89,
                  child: AnimatedSwitcher(
                    duration: duration,
                    child: Icon(
                      n <= (value ?? 0)
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      key: ValueKey(n <= (value ?? 0)),
                      size: aspect == null ? 36 : 29,
                      color: n <= (value ?? 0)
                          ? colors.tertiary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ReviewFields extends StatelessWidget {
  const ReviewFields({
    super.key,
    required this.scores,
    required this.recommended,
    required this.onScore,
    required this.onRecommend,
  });
  final Map<String, int> scores;
  final bool? recommended;
  final void Function(String, int?)? onScore;
  final ValueChanged<bool?>? onRecommend;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.titleSmall;
    return LayoutBuilder(
      builder: (context, box) {
        // Switch all rows together so the five star columns stay aligned.
        final stacked =
            box.maxWidth <
            220 +
                12 +
                MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 14) *
                    7;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final key in restaurantReviewAspects) ...[
              Padding(
                padding: EdgeInsets.symmetric(vertical: stacked ? 6 : 3),
                child: Flex(
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: stacked
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  children: [
                    if (stacked)
                      Text(restaurantReviewAspectLabel(l, key), style: style)
                    else
                      Expanded(
                        child: Text(
                          restaurantReviewAspectLabel(l, key),
                          style: style,
                        ),
                      ),
                    ReviewStars(
                      value: scores[key],
                      aspect: key,
                      onChanged: onScore == null
                          ? null
                          : (n) => onScore!(key, scores[key] == n ? null : n),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: .6,
                color: theme.colorScheme.outlineVariant,
              ),
            ],
            const SizedBox(height: 14),
            Text(l.reviewWouldRecommend, style: style),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              children: [
                for (final choice in [true, false])
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: Icon(
                      choice
                          ? Icons.thumb_up_outlined
                          : Icons.thumb_down_outlined,
                      size: 17,
                      color: recommended == choice
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                    label: Text(choice ? l.reviewYes : l.reviewNo),
                    selectedColor: theme.colorScheme.primary,
                    labelStyle: style?.copyWith(
                      color: recommended == choice
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                    selected: recommended == choice,
                    onSelected: onRecommend == null
                        ? null
                        : (selected) => onRecommend!(selected ? choice : null),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class ReviewBreakdown extends StatelessWidget {
  const ReviewBreakdown({
    super.key,
    required this.scores,
    required this.recommended,
  });
  final Map<String, int> scores;
  final bool? recommended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), l = AppLocalizations.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final key in restaurantReviewAspects)
              if (scores[key] case final int n)
                Semantics(
                  label: l.reviewAspectScore(
                    restaurantReviewAspectLabel(l, key),
                    n,
                  ),
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            restaurantReviewAspectLabel(l, key),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(width: 6),
                        for (int i = 1; i <= 5; i++)
                          Icon(
                            i <= n
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 16,
                            color: i <= n
                                ? colors.tertiary
                                : colors.onSurfaceVariant,
                          ),
                      ],
                    ),
                  ),
                ),
            if (recommended case final bool yes) ...[
              if (scores.isNotEmpty)
                Divider(height: 16, color: colors.outlineVariant),
              Row(
                children: [
                  Icon(
                    yes ? Icons.thumb_up_outlined : Icons.thumb_down_outlined,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      yes ? l.reviewRecommends : l.reviewWouldNotRecommend,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
