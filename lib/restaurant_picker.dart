import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'business_menu.dart';
import 'restaurant_logo.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_catalog.dart';
import 'restaurant_profile_repository.dart';

List<BusinessMenuItem> restaurantItems(RestaurantProfileData r) =>
    (r.values['menuItems'] is List ? r.values['menuItems'] as List : const [])
        .map(BusinessMenuItem.parse)
        .whereType<BusinessMenuItem>()
        .where((item) => item.reviewStatus == 'approved')
        .toList();

String normalizeRestaurantSearch(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[áàâä]'), 'a')
    .replaceAll(RegExp('[íìîï]'), 'i')
    .replaceAll(RegExp('[óòôö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

final _searchFields = Expando<List<(String, int)>>();

List<(String, int)> _indexedFields(RestaurantProfileData r) =>
    _searchFields[r] ??= [
      for (final entry in [
        (r.name, 100),
        (r.arabicName, 100),
        (r.postTagName, 98),
        (r.brand, 94),
        (r.branch, 76),
        (r.neighborhood, 65),
        (r.cuisine, 62),
        (r.category, 60),
        for (final category in r.categories) (category, 60),
        (r.city, 50),
        (r.location, 45),
        (r.text('addressAr'), 45),
        for (final item in restaurantItems(r)) ...[
          (item.name, 35),
          (item.originalName ?? '', 35),
          (item.category, 30),
        ],
      ])
        if (entry.$1.isNotEmpty)
          (normalizeRestaurantSearch(entry.$1), entry.$2),
    ];

/// The catalog ranks controlled metadata and excludes social popularity.
int? restaurantSearchScore(RestaurantProfileData r, String query) {
  if (!r.discoverable || r.name.isEmpty) return null;
  final normalized = normalizeRestaurantSearch(query);
  final quality =
      (r.locationConfirmed ? 3 : 0) +
      (r.menuCheckedAt != null ? 2 : 0) +
      (r.location.isNotEmpty ? 1 : 0);
  if (normalized.isEmpty) return query.trim().isEmpty ? quality : null;
  final fields = _indexedFields(r);
  final exact = fields
      .where((entry) => entry.$1 == normalized)
      .map((entry) => entry.$2)
      .fold(0, (a, b) => a > b ? a : b);
  if (exact > 0) return 1000 + exact + quality;
  var score = quality;
  for (final word in normalized.split(' ')) {
    var best = 0;
    for (final (field, weight) in fields) {
      final match = field.contains(word)
          ? weight
          : word.length >= 5 &&
                field.split(' ').any((token) => _oneEditAway(word, token))
          ? 10
          : 0;
      if (match > best) best = match;
    }
    if (best == 0) return null;
    score += best;
  }
  return score;
}

bool restaurantMatches(RestaurantProfileData r, String query) =>
    restaurantSearchScore(r, query) != null;

bool _oneEditAway(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  if (a.length > b.length) return _oneEditAway(b, a);
  var index = 0;
  while (index < a.length && a[index] == b[index]) {
    index++;
  }
  if (index == a.length) return true;
  if (a.length < b.length) return a.substring(index) == b.substring(index + 1);
  if (a.substring(index + 1) == b.substring(index + 1)) return true;
  return index + 1 < a.length &&
      a[index] == b[index + 1] &&
      a[index + 1] == b[index] &&
      a.substring(index + 2) == b.substring(index + 2);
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
class RestaurantPicker extends StatefulWidget {
  const RestaurantPicker({
    super.key,
    this.source,
    this.catalog,
    this.selectedId,
    this.claimableOnly = false,
  }) : assert(source == null || catalog == null);
  final String? selectedId;
  final bool claimableOnly;
  final Stream<List<RestaurantProfileData>>? source;
  final RestaurantCatalog? catalog;
  @override
  State<RestaurantPicker> createState() => _RestaurantPickerState();
}

class _RestaurantPickerState extends State<RestaurantPicker> {
  final search = TextEditingController();
  late final RestaurantCatalog? catalog;
  Timer? debounce;
  String query = '';

  @override
  void initState() {
    super.initState();
    catalog = widget.source != null
        ? null
        : widget.catalog ??
              RestaurantCatalog.firestore(
                FirebaseFirestore.instance,
                claimableOnly: widget.claimableOnly,
              );
    if (catalog case final active? when active.rows == null) {
      unawaited(active.loadMore());
    }
  }

  void applySearch(String value) {
    debounce?.cancel();
    setState(() => query = value);
    catalog?.setSearching(normalizeRestaurantSearch(value).isNotEmpty);
  }

  @override
  void dispose() {
    debounce?.cancel();
    if (widget.catalog == null) catalog?.dispose();
    search.dispose();
    super.dispose();
  }

  Widget results(
    List<RestaurantProfileData> restaurants, {
    bool loading = false,
    bool complete = true,
    String? status,
    VoidCallback? action,
    String? actionLabel,
  }) {
    final l = AppLocalizations.of(context);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final ranked = <(RestaurantProfileData, int)>[];
    for (final row in restaurants) {
      if (widget.claimableOnly && !row.claimable) continue;
      final score = restaurantSearchScore(row, query);
      if (score != null) ranked.add((row, score));
    }
    final searching = normalizeRestaurantSearch(query).isNotEmpty;
    ranked.sort((a, b) {
      if (searching) {
        final relevance = b.$2.compareTo(a.$2);
        if (relevance != 0) return relevance;
      }
      final byName = a.$1.name.compareTo(b.$1.name);
      return byName == 0 ? a.$1.id.compareTo(b.$1.id) : byName;
    });

    return ListView.builder(
      itemCount: ranked.length + 1,
      itemBuilder: (context, index) {
        if (index == ranked.length) {
          return Column(
            children: [
              if (loading)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: LinearProgressIndicator(
                    semanticsLabel: l.mapLoadingRestaurants,
                  ),
                ),
              if (status != null || (ranked.isEmpty && complete && !loading))
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    status ?? (widget.claimableOnly ? l.bizClaimEmpty : l.ui48),
                    textAlign: TextAlign.center,
                  ),
                ),
              if (!loading && action != null && actionLabel != null)
                TextButton(onPressed: action, child: Text(actionLabel)),
            ],
          );
        }
        final row = ranked[index].$1;
        final address = arabic ? row.text('addressAr') : '';
        return ListTile(
          key: ValueKey(row.id),
          leading: RestaurantLogo(row, size: 44, radius: 12, decodeWidth: 100),
          title: Text(
            arabic && row.arabicName.isNotEmpty ? row.arabicName : row.name,
          ),
          subtitle: Text(
            address.isNotEmpty ? address : row.location,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: row.id == widget.selectedId
              ? const Icon(Icons.check)
              : row.verified
              ? const Icon(Icons.verified, size: 20)
              : null,
          onTap: () => Navigator.pop(context, row),
        );
      },
    );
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
                onChanged: (value) {
                  debounce?.cancel();
                  debounce = Timer(
                    const Duration(milliseconds: 220),
                    () => applySearch(value),
                  );
                },
                onSubmitted: applySearch,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l.dirSearch,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: switch (catalog) {
                final active? => ListenableBuilder(
                  listenable: active,
                  builder: (_, _) {
                    final retry = active.cached || active.failed;
                    return results(
                      active.rows ?? const [],
                      loading: active.loading,
                      complete: active.complete,
                      status: active.failed
                          ? l.placesCloudError
                          : active.cached
                          ? l.mapCachedRestaurants
                          : !active.complete && !active.loading
                          ? l.placesSearchPartial
                          : null,
                      action: active.complete
                          ? null
                          : retry
                          ? active.refresh
                          : active.loadMore,
                      actionLabel: retry ? l.retry : l.placesMore,
                    );
                  },
                ),
                null => StreamBuilder<List<RestaurantProfileData>>(
                  stream: widget.source,
                  builder: (_, snapshot) => results(
                    snapshot.data ?? const [],
                    status: snapshot.hasError ? l.placesCloudError : null,
                    loading: !snapshot.hasData && !snapshot.hasError,
                  ),
                ),
              },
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
