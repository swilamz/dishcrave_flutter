import 'l10n/app_localizations.dart';

const restaurantReviewAspects = [
  'taste',
  'value',
  'service',
  'atmosphere',
  'portion',
];

String restaurantReviewAspectLabel(AppLocalizations l, String key) =>
    switch (key) {
      'taste' => l.reviewTaste,
      'value' => l.reviewValue,
      'service' => l.reviewService,
      'atmosphere' => l.reviewAtmosphere,
      'portion' => l.reviewPortion,
      _ => '',
    };
