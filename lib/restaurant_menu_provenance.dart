import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/app_localizations.dart';
import 'restaurant_profile_repository.dart';
import 'widgets.dart';

class RestaurantMenuProvenance extends StatelessWidget {
  const RestaurantMenuProvenance(this.restaurant, {super.key});

  final RestaurantProfileData restaurant;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final dates = MaterialLocalizations.of(context);
    final text = switch ((restaurant.menuCheckedAt, restaurant.menuUpdatedAt)) {
      (final checked?, _) => l.listingMenuChecked(
        dates.formatMediumDate(checked),
      ),
      (_, final updated?) => l.listingMenuUpdated(
        dates.formatMediumDate(updated),
      ),
      _ => l.listingMenuUnconfirmed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: Theme.of(context).textTheme.bodySmall),
        if (restaurant.menuSource case final source?)
          TextButton.icon(
            onPressed: () async {
              var opened = false;
              try {
                opened = await launchUrl(
                  source,
                  mode: LaunchMode.externalApplication,
                );
              } catch (_) {
                // Browser availability depends on the device.
              }
              if (!opened && context.mounted) notice(context, l.bizLoadError);
            },
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(l.dirSource),
          ),
      ],
    );
  }
}
