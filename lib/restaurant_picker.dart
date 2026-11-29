import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'business_menu.dart';
import 'restaurant_logo.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_profile_repository.dart';

List<BusinessMenuItem> restaurantItems(RestaurantProfileData r) =>
    (r.values['menuItems'] is List ? r.values['menuItems'] as List : const [])
        .map(BusinessMenuItem.parse)
        .whereType<BusinessMenuItem>()
        .where((item) => item.reviewStatus == 'approved')
        .toList();

bool restaurantMatches(RestaurantProfileData r, String query) {
  if (!r.discoverable) return false;
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final text = [
    r.name,
    r.text('nameAr'),
    r.category,
    r.text('cuisine'),
    r.location,
    for (final key in [
      'addressAr',
      'branch',
      'neighborhood',
      'neighbourhood',
      'district',
      'city',
    ])
      r.text(key),
  ].join(' ').toLowerCase();
  return text.contains(q) ||
      restaurantItems(r).any((item) => item.name.toLowerCase().contains(q));
}

Future<RestaurantProfileData?> pickRestaurant(
  BuildContext context, {
  String? selectedId,
  bool claimableOnly = false,
}) => showModalBottomSheet<RestaurantProfileData>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: (_) =>
      RestaurantPicker(selectedId: selectedId, claimableOnly: claimableOnly),
);

/// One canonical, searchable selector shared by creation and review entry.
/// Queries are bounded and expand only when the user asks for another page.
class RestaurantPicker extends StatefulWidget {
  const RestaurantPicker({
    super.key,
    this.source,
    this.selectedId,
    this.claimableOnly = false,
  });
  final String? selectedId;
  final bool claimableOnly;
  final Stream<List<RestaurantProfileData>>? source;
  @override
  State<RestaurantPicker> createState() => _RestaurantPickerState();
}

class _RestaurantPickerState extends State<RestaurantPicker> {
  final search = TextEditingController();
  String query = '';
  int limit = 30;
  late Stream<List<RestaurantProfileData>> source;
  void connect() {
    if (widget.source case final injected?) {
      source = injected;
      return;
    }
    Query<Map<String, dynamic>> restaurants = FirebaseFirestore.instance
        .collection('restaurants');
    if (widget.claimableOnly) {
      restaurants = restaurants.where(
        Filter.or(
          Filter('listingKind', isEqualTo: 'unclaimed'),
          Filter('managementReviewRequired', isEqualTo: true),
        ),
      );
    }
    source = (widget.claimableOnly ? restaurants : restaurants.orderBy('name'))
        .limit(limit)
        .snapshots()
        .map(
          (s) =>
              s.docs.map((d) => RestaurantProfileData(d.id, d.data())).toList(),
        );
  }

  @override
  void initState() {
    super.initState();
    connect();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: TextField(
                controller: search,
                onChanged: (v) => setState(() => query = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.dirSearch,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<RestaurantProfileData>>(
                stream: source,
                builder: (context, s) {
                  if (s.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: () => setState(connect),
                        child: Text(l.retry),
                      ),
                    );
                  }
                  if (!s.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final rows = s.data!
                      .where((r) => !widget.claimableOnly || r.claimable)
                      .where((r) => restaurantMatches(r, query))
                      .toList();
                  if (widget.claimableOnly) {
                    rows.sort((a, b) => a.name.compareTo(b.name));
                  }
                  return ListView(
                    children: [
                      if (rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            widget.claimableOnly ? l.bizClaimEmpty : l.ui48,
                          ),
                        ),
                      for (final r in rows)
                        ListTile(
                          leading: RestaurantLogo(
                            r,
                            size: 44,
                            radius: 12,
                            decodeWidth: 100,
                          ),
                          title: Text(r.name),
                          subtitle: Text(
                            r.location,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: r.id == widget.selectedId
                              ? const Icon(Icons.check)
                              : r.verified
                              ? const Icon(Icons.verified, size: 20)
                              : null,
                          onTap: () => Navigator.pop(context, r),
                        ),
                      if (s.data!.length >= limit && limit < 300)
                        TextButton(
                          onPressed: () => setState(() {
                            limit += 30;
                            connect();
                          }),
                          child: Text(l.bizLoadMore),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<BusinessMenuItem?> pickMenuItem(
  BuildContext context,
  RestaurantProfileData restaurant, {
  String? selectedId,
}) => showModalBottomSheet<BusinessMenuItem>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      MenuItemPicker(restaurant: restaurant, selectedId: selectedId),
);

class MenuItemPicker extends StatefulWidget {
  const MenuItemPicker({super.key, required this.restaurant, this.selectedId});
  final RestaurantProfileData restaurant;
  final String? selectedId;
  @override
  State<MenuItemPicker> createState() => _MenuItemPickerState();
}

class _MenuItemPickerState extends State<MenuItemPicker> {
  final search = TextEditingController();
  String query = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        rows = restaurantItems(widget.restaurant).where(
          (i) => '${i.name} ${i.originalName ?? ''} ${i.category}'
              .toLowerCase()
              .contains(query.trim().toLowerCase()),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                widget.restaurant.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: TextField(
                controller: search,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  hintText: l.dirChooseItem,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(l.dirNoItems),
                    ),
                  for (final item in rows)
                    ListTile(
                      title: Text(item.name),
                      subtitle: Text(item.category),
                      trailing: item.id == widget.selectedId
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () => Navigator.pop(context, item),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
