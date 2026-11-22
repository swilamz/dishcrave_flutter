import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'restaurant_logo_assets.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_profile_repository.dart';

/// Shared identity image for restaurant headers and list rows.
class RestaurantLogo extends StatelessWidget {
  const RestaurantLogo(
    this.restaurant, {
    super.key,
    required this.size,
    required this.radius,
    required this.decodeWidth,
    this.imageBuilder,
  });

  final RestaurantProfileData restaurant;
  final double size, radius;
  final int decodeWidth;
  final RestaurantImageBuilder? imageBuilder;

  Widget _initialsTile(BuildContext context) {
    final brand = restaurant.name.split(' · ').first.trim();
    final initials = brand
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ExcludeSemantics(
      child: ColoredBox(
        color: scheme.secondaryContainer,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(size * .12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: initials.isEmpty
                  ? Icon(
                      Icons.storefront_outlined,
                      size: size * .52,
                      color: scheme.onSecondaryContainer,
                    )
                  : Text(
                      initials,
                      maxLines: 1,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontSize: size * .39,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _directoryImage(BuildContext context) {
    final bundledAsset = restaurantLogoAssets[restaurant.id];
    if (bundledAsset == null) return _initialsTile(context);
    return Image.asset(
      bundledAsset,
      fit: BoxFit.contain,
      cacheWidth: decodeWidth,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => _initialsTile(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logoId = restaurant.logo;
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: logoId.isEmpty
            ? _directoryImage(context)
            : imageBuilder?.call(logoId, BoxFit.contain, decodeWidth) ??
                  restaurantImage(
                    context,
                    logoId,
                    BoxFit.contain,
                    decodeWidth,
                    errorBuilder: (retry) => Tooltip(
                      message: AppLocalizations.of(context).retry,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: retry,
                        child: _directoryImage(context),
                      ),
                    ),
                  ),
      ),
    );
  }
}
