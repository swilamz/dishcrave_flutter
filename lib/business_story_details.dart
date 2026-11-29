import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'restaurant_logo.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';

class StoryRestaurantIdentity extends StatelessWidget {
  const StoryRestaurantIdentity(this.restaurant, {super.key});

  final RestaurantProfileData restaurant;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            RestaurantLogo(restaurant, size: 44, radius: 12, decodeWidth: 132),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l.storyPostingAs(restaurant.name),
                style: theme.textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.location_on_outlined,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                restaurant.storyLocation.isEmpty
                    ? l.storyLocationMissing
                    : restaurant.storyLocation,
                semanticsLabel:
                    '${l.location}: ${restaurant.storyLocation.isEmpty ? l.storyLocationMissing : restaurant.storyLocation}',
                key: const ValueKey('business-story-location'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class StoryProductField extends StatelessWidget {
  const StoryProductField({
    super.key,
    required this.restaurant,
    required this.selectedId,
    required this.onChanged,
  });

  final RestaurantProfileData restaurant;
  final String? selectedId;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final items = restaurantItems(restaurant);
    final selected = items.where((item) => item.id == selectedId).firstOrNull;
    final change = onChanged;
    return ListTile(
      tileColor: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      leading: const Icon(Icons.restaurant_outlined),
      title: Text(
        selected?.name ?? l.storyTagProduct,
        semanticsLabel: selected == null
            ? null
            : '${l.storyTagProduct}: ${selected.name}',
      ),
      subtitle: selectedId != null && selected == null
          ? Text(l.itemUnavailable)
          : items.isEmpty
          ? Text(l.dirNoItems)
          : null,
      trailing: selectedId != null
          ? IconButton(
              tooltip: l.dirRemove,
              onPressed: change == null ? null : () => change(null),
              icon: const Icon(Icons.close),
            )
          : items.isEmpty
          ? null
          : const Icon(Icons.search),
      onTap: change == null || items.isEmpty
          ? null
          : () async {
              final item = await pickMenuItem(
                context,
                restaurant,
                selectedId: selectedId,
              );
              if (context.mounted && item != null) change(item.id);
            },
    );
  }
}
