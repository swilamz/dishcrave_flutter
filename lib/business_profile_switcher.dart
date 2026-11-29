import 'package:flutter/material.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_logo.dart';
import 'social_store.dart';

Future<bool> showProfileSwitcher(
  BuildContext context, {
  bool businessOnly = false,
}) async {
  final original = SocialScope.read(context);
  final uid = original.profileUserId;
  final session = original.accountSessionVersion;
  return await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) {
          final store = SocialScope.of(sheetContext);
          final l = AppLocalizations.of(sheetContext);
          final current =
              store.profileUserId == uid &&
              store.accountSessionVersion == session;

          void choose(String? restaurantId) {
            if (!current ||
                (restaurantId != null &&
                    store.managedBusiness(restaurantId) == null)) {
              return;
            }
            store.selectBusiness(restaurantId);
            Navigator.pop(sheetContext, true);
          }

          return SafeArea(
            top: false,
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (businessOnly) ListTile(title: Text(l.storyChooseBusiness)),
                if (current && !businessOnly && store.accountKind != 'business')
                  ListTile(
                    leading: const BrandIcon(Icons.person_outline),
                    title: Text(l.ownerCustomerProfile),
                    trailing: store.isBusinessContext
                        ? null
                        : const BrandIcon(Icons.check),
                    onTap: () => choose(null),
                  ),
                if (current)
                  for (final restaurant in store.managedBusinesses)
                    ListTile(
                      leading: RestaurantLogo(
                        restaurant,
                        size: 44,
                        radius: 12,
                        decodeWidth: 132,
                      ),
                      title: Text(restaurant.name),
                      trailing: store.activeBusiness?.id == restaurant.id
                          ? const BrandIcon(Icons.check)
                          : null,
                      onTap: () => choose(restaurant.id),
                    ),
                if (!current ||
                    (businessOnly && store.managedBusinesses.isEmpty))
                  ListTile(title: Text(l.storyBusinessUnavailable)),
              ],
            ),
          );
        },
      ) ??
      false;
}
