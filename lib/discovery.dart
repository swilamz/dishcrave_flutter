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
                          backgroundColor: cream,
                          foregroundColor: teal,
                        ),
                        onPressed: () => s.savePlace(place.id),
                        icon: Icon(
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
              style: const TextStyle(color: muted, fontSize: 12),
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
        title: const Text('At the table'),
        actions: [
          IconButton(
            tooltip: 'Save ${r.name}',
            onPressed: () => s.savePlace(r.id),
            icon: Icon(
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
                Text(r.name, style: heading),
                const SizedBox(height: 8),
                Text(
                  '${r.cuisine}  ·  ★ ${r.rating}',
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'A place to gather, discover, and come back for one more bite.',
                  style: TextStyle(color: muted, height: 1.5),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Sample place',
                  style: TextStyle(color: muted, fontSize: 11),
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
                                color: section == v ? teal : muted,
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
                  const Expanded(
                    child: Text(
                      'Menu items · Prices in EGP',
                      style: TextStyle(color: muted, fontSize: 12),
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
                    icon: const Icon(Icons.auto_awesome, size: 16),
                    label: const Text('Scan menu'),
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
                subtitle: const Text('Tap to review this meal'),
                trailing: Text(
                  'EGP ${meal.price.toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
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
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (_) => ReviewSheet(r),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Share your experience'),
              ),
            ),
            if (reviews.isEmpty)
              const EmptyState(
                'Your recommendation matters',
                'Be the first to add a review. Reviews stay on this phone until places are connected.',
              ),
            ...reviews.map(
              (review) => ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
                leading: Avatar(review['name']),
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
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'This is a sample restaurant from the original Dishcrave collection. Browse food stories and save it for inspiration. Verified locations, opening hours, and live community ratings will arrive with the restaurant service.',
                style: TextStyle(height: 1.6, color: muted),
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
                icon: Icon(
                  i < rating ? Icons.star : Icons.star_border,
                  color: rust,
                ),
              ),
            ),
          ),
          DropdownButtonFormField<int>(
            initialValue: meal?.id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Which meal?'),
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
            decoration: const InputDecoration(
              labelText: 'Amount paid (EGP, optional)',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: input,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'What would you recommend?',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (input.text.trim().isEmpty) {
                notice(context, 'Write a few words about your experience.');
                return;
              }
              final amount = double.tryParse(paid.text.trim());
              if (paid.text.trim().isNotEmpty &&
                  (amount == null || !amount.isFinite || amount < 0)) {
                notice(context, 'Enter a valid amount paid.');
                return;
              }
              if (meal == null) {
                notice(context, 'Choose the meal you are reviewing.');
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
            child: const Text('Save recommendation'),
          ),
        ],
      ),
    ),
  );
}
