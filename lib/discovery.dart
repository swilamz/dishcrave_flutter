import 'public_profile.dart';
import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'data.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'post_widgets.dart';
import 'menu_scanner.dart';

void openRestaurant(BuildContext context, Restaurant place) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => RestaurantDiscovery(place)),
);

class PlaceCard extends StatelessWidget {
  const PlaceCard(this.place, {super.key});
  final Restaurant place;
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    return InkWell(
      onTap: () => openRestaurant(context, place),
      child: SizedBox(
        width: 240,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 155,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FoodImage(restaurantPhoto(place.id)),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: IconButton.filled(
                        tooltip: 'Save ${place.name}',
                        style: IconButton.styleFrom(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surface,
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .primary,
                        ),
                        onPressed: () => s.savePlace(place.id),
                        icon: BrandIcon(
                          s.savedRestaurants.contains(place.id)
                              ? Icons.bookmark
                              : Icons.bookmark_border,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              place.name,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            Text(
              '${place.cuisine}  ·  ★ ${place.rating}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RestaurantDiscovery extends StatefulWidget {
  const RestaurantDiscovery(this.place, {super.key});
  final Restaurant place;
  @override
  State<RestaurantDiscovery> createState() => _RestaurantDiscoveryState();
}

class _RestaurantDiscoveryState extends State<RestaurantDiscovery> {
  String section = 'Stories';
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context), r = widget.place;
    final posts = s.posts.where((p) => p.restaurantId == r.id).toList();
    final reviews = s.reviews['${r.id}'] ?? [];
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).ui6),
        actions: [
          IconButton(
            tooltip: 'Save ${r.name}',
            onPressed: () => s.savePlace(r.id),
            icon: BrandIcon(
              s.savedRestaurants.contains(r.id)
                  ? Icons.bookmark
                  : Icons.bookmark_border,
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          SizedBox(height: 220, child: FoodImage(restaurantPhoto(r.id))),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.name,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${r.cuisine}  ·  ★ ${r.rating}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).completion1,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  AppLocalizations.of(context).completion35,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: ['Stories', 'Menu', 'Reviews', 'About']
                      .map(
                        (v) => Expanded(
                          child: TextButton(
                            onPressed: () => setState(() => section = v),
                            child: Text(
                              v,
                              style: TextStyle(
                                color: section == v
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                fontWeight: section == v
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          if (section == 'Stories') PhotoGrid(posts),
          if (section == 'Menu') ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).completion29,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MenuScannerScreen(restaurantId: r.id),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    icon: const BrandIcon(Icons.auto_awesome, size: 16),
                    label: Text(AppLocalizations.of(context).ui67),
                  ),
                ],
              ),
            ),
            ...menuFor(r.id).map(
              (meal) => ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                title: Text(
                  meal.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(AppLocalizations.of(context).ui83),
                trailing: Text(
                  'EGP ${meal.price.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
                      ? AnimationStyle.noAnimation
                      : null,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => ReviewSheet(r, initialMeal: meal),
                ),
              ),
            ),
          ],
          if (section == 'Reviews') ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
                      ? AnimationStyle.noAnimation
                      : null,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => ReviewSheet(r),
                ),
                icon: const BrandIcon(Icons.edit_outlined, size: 18),
                label: Text(AppLocalizations.of(context).ui71),
              ),
            ),
            if (reviews.isEmpty)
              EmptyState(
                AppLocalizations.of(context).ui98,
                AppLocalizations.of(context).completion7,
              ),
            ...reviews.map(
              (review) => ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                leading: review['uid'] != null && s.remotePosts != null
                    ? UserAvatar(
                        review['uid'],
                        review['name'],
                        onTap: () => openUserProfile(context, review['uid']),
                      )
                    : Avatar(review['name']),
                title: Text(
                  '${review['name']}  ·  ${'★' * (review['rating'] as int)}',
                ),
                subtitle: Text(
                  [
                    if (review['dishId'] != null)
                      restaurantMenu
                              .where((m) => m.id == review['dishId'])
                              .firstOrNull
                              ?.name ??
                          'Meal',
                    review['text'],
                    if (review['paid'] != null)
                      "Paid ${review['currency'] ?? 'USD'} ${(review['paid'] as num).toStringAsFixed(2)}",
                  ].join('\n'),
                ),
              ),
            ),
          ],
          if (section == 'About')
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                AppLocalizations.of(context).static5,
                style: TextStyle(
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

class ReviewSheet extends StatefulWidget {
  const ReviewSheet(this.place, {super.key, this.initialMeal});
  final MenuMeal? initialMeal;
  final Restaurant place;
  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  final input = TextEditingController();
  int rating = 5;
  MenuMeal? meal;
  final paid = TextEditingController();
  @override
  void initState() {
    super.initState();
    meal = widget.initialMeal;
    if (meal != null) paid.text = meal!.price.toStringAsFixed(2);
  }

  @override
  void dispose() {
    input.dispose();
    paid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      12,
      24,
      MediaQuery.viewInsetsOf(context).bottom + 28,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How was ${widget.place.name}?',
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
          ),
          Row(
            children: List.generate(
              5,
              (i) => IconButton(
                tooltip: '${i + 1} stars',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 34,
                  height: 44,
                ),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() => rating = i + 1),
                icon: BrandIcon(
                  i < rating ? Icons.star : Icons.star_border,
                  color: Theme.of(context).colorScheme.tertiary,
                ),
              ),
            ),
          ),
          DropdownButtonFormField<int>(
            initialValue: meal?.id,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).ui95,
            ),
            items: menuFor(widget.place.id)
                .map(
                  (m) => DropdownMenuItem(
                    value: m.id,
                    child: Text(m.name, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (id) => setState(() {
              meal = menuFor(widget.place.id).firstWhere((m) => m.id == id);
              paid.text = meal!.price.toStringAsFixed(2);
            }),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: paid,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).ui4,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: input,
            maxLength: 1000,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context).ui93,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (input.text.trim().isEmpty) {
                notice(context, AppLocalizations.of(context).completion46);
                return;
              }
              final amount = double.tryParse(paid.text.trim());
              if (paid.text.trim().isNotEmpty &&
                  (amount == null || !amount.isFinite || amount < 0)) {
                notice(context, AppLocalizations.of(context).completion22);
                return;
              }
              if (meal == null) {
                notice(context, AppLocalizations.of(context).completion12);
                return;
              }
              SocialScope.of(context).review(
                widget.place.id,
                input.text,
                rating,
                dishId: meal!.id,
                paid: amount,
              );
              Navigator.pop(context);
            },
            child: Text(AppLocalizations.of(context).ui65),
          ),
        ],
      ),
    ),
  );
}
