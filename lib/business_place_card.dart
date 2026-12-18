import 'restaurant_rating.dart';

import 'package:flutter/material.dart';
import 'inline_loading.dart';

import 'business.dart';
import 'restaurant_picker.dart';
import 'restaurant_catalog.dart';
import 'restaurant_discovery_filters.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_listing_photo.dart';
import 'restaurant_logo.dart';
import 'restaurant_profile_repository.dart';
import 'social_store.dart';
import 'widgets.dart';

bool matchesBusinessCategory(RestaurantProfileData r, String category) {
  if (category == 'All') return true;
  final value = normalizeRestaurantSearch(
    [
      r.category,
      r.cuisine,
      ...r.categories,
      for (final item in restaurantItems(r)) item.category,
    ].join(' '),
  );
  final labels = switch (category) {
    'Coffee' => ['coffee', 'cafe', 'قهوة', 'مقهى', 'كافيه'],
    'Burgers' => ['burger', 'برجر', 'برغر'],
    'Pizza' => ['pizza', 'بيتزا'],
    'Sushi' => ['sushi', 'سوشي'],
    'Dessert' => ['dessert', 'حلويات', 'حلوى'],
    _ => [category],
  };
  return labels.any(
    (label) => value.contains(normalizeRestaurantSearch(label)),
  );
}

bool matchesBusinessPlace(
  RestaurantProfileData r,
  String query,
  String category, {
  RestaurantFilters filters = noRestaurantFilters,
  DateTime? now,
}) =>
    matchesBusinessCategory(r, category) &&
    restaurantMatches(r, query) &&
    matchesRestaurantFilters(r, filters, now ?? DateTime.now());

List<RestaurantProfileData> rankBusinessPlaces(
  Iterable<RestaurantProfileData> rows,
  String query,
  String category, {
  RestaurantFilters filters = noRestaurantFilters,
}) {
  final now = DateTime.now();
  final results =
      [
        for (final r in rows)
          if (matchesBusinessCategory(r, category) &&
              matchesRestaurantFilters(r, filters, now))
            if (restaurantSearchScore(r, query) case final score?) (r, score),
      ]..sort((a, b) {
        final score = b.$2.compareTo(a.$2);
        if (score != 0) return score;
        final name = a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
        return name != 0 ? name : a.$1.id.compareTo(b.$1.id);
      });
  return results.map((entry) => entry.$1).toList(growable: false);
}

class BusinessPlacesList extends StatefulWidget {
  const BusinessPlacesList({
    super.key,
    required this.query,
    required this.category,
    required this.catalog,
    this.compact = false,
    this.onClear,
    this.onOpen,
    this.filters = noRestaurantFilters,
  });
  final String query, category;
  final RestaurantCatalog catalog;
  final bool compact;
  final VoidCallback? onClear;
  final ValueChanged<String>? onOpen;
  final RestaurantFilters filters;

  @override
  State<BusinessPlacesList> createState() => _BusinessPlacesListState();
}

class _BusinessPlacesListState extends State<BusinessPlacesList> {
  int visibleLimit = 6;

  @override
  void didUpdateWidget(BusinessPlacesList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query ||
        oldWidget.category != widget.category ||
        oldWidget.filters != widget.filters ||
        oldWidget.catalog != widget.catalog) {
      visibleLimit = 6;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.catalog,
    builder: (context, _) {
      final catalog = widget.catalog;
      final l = AppLocalizations.of(context);
      final arabic = Localizations.localeOf(context).languageCode == 'ar';
      final rows = rankBusinessPlaces(
        catalog.rows ?? const [],
        widget.query,
        widget.category,
        filters: widget.filters,
      );
      final canShowMore = rows.length > visibleLimit;
      return Column(
        children: [
          for (final row in rows.take(visibleLimit))
            if (widget.compact)
              ListTile(
                key: ValueKey(row.id),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: RestaurantLogo(
                  row,
                  size: 44,
                  radius: 12,
                  decodeWidth: 132,
                ),
                title: Text(
                  arabic && row.arabicName.isNotEmpty
                      ? row.arabicName
                      : row.name,
                ),
                subtitle: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RestaurantRating(row.customerRating),
                    switch (arabic ? row.text('addressAr') : '') {
                      final address when address.isNotEmpty => Text(address),
                      _ when row.location.isNotEmpty => Text(row.location),
                      _ => const SizedBox.shrink(),
                    },
                  ],
                ),
                onTap: () {
                  if (widget.onOpen case final open?) {
                    open(row.id);
                  } else {
                    Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RestaurantBusinessProfile(id: row.id),
                      ),
                    );
                  }
                },
              )
            else
              Padding(
                key: ValueKey(row.id),
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  row == rows.last ? 0 : 20,
                ),
                child: BusinessPlaceCard(row),
              ),
          if (catalog.loading && !catalog.refreshing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: InlineLoading(),
            ),
          if (catalog.cached ||
              catalog.failed ||
              (!catalog.loading && !catalog.complete))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                catalog.failed
                    ? l.placesCloudError
                    : catalog.cached
                    ? l.mapCachedRestaurants
                    : l.placesSearchPartial,
                textAlign: TextAlign.center,
              ),
            ),
          if (rows.isEmpty && catalog.complete && !catalog.loading)
            EmptyState(
              widget.filters == noRestaurantFilters
                  ? l.mapNoResults
                  : l.discoveryFiltersEmpty,
              l.ui86,
            ),
          if (rows.isEmpty &&
              catalog.complete &&
              widget.onClear != null &&
              (widget.query.isNotEmpty ||
                  widget.category != 'All' ||
                  widget.filters != noRestaurantFilters))
            TextButton(
              onPressed: widget.onClear,
              child: Text(l.placesClearFilters),
            ),
          if (canShowMore || (!catalog.complete && !catalog.loading))
            TextButton(
              onPressed: catalog.failed || catalog.cached
                  ? catalog.refresh
                  : canShowMore
                  ? () => setState(() => visibleLimit += 6)
                  : () => catalog.loadMore(batches: 3),
              child: Text(
                catalog.failed || catalog.cached ? l.retry : l.placesMore,
              ),
            ),
        ],
      );
    },
  );
}

class BusinessPlaceCard extends StatefulWidget {
  const BusinessPlaceCard(
    this.restaurant, {
    super.key,
    this.repository,
    this.imageBuilder,
    this.onOpen,
  });
  final RestaurantProfileData restaurant;
  final RestaurantProfileRepository? repository;
  final RestaurantImageBuilder? imageBuilder;
  final VoidCallback? onOpen;
  @override
  State<BusinessPlaceCard> createState() => _BusinessPlaceCardState();
}

class _BusinessPlaceCardState extends State<BusinessPlaceCard> {
  RestaurantProfileRepository? repo;
  Stream<bool>? stream;
  String? uid;
  bool saving = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = SocialScope.of(context).profileUserId;
    if (uid != next) {
      uid = next;
      saving = false;
      stream = uid == null
          ? null
          : (repo ??=
                    widget.repository ?? FirestoreRestaurantProfileRepository())
                .saved(widget.restaurant.id, uid!);
    }
  }

  @override
  void didUpdateWidget(BusinessPlaceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.restaurant.id != widget.restaurant.id && uid != null) {
      stream = repo!.saved(widget.restaurant.id, uid!);
      saving = false;
    }
  }

  Future<void> save(bool selected) async {
    if (saving || uid == null) return;
    final originalUid = uid!, id = widget.restaurant.id;
    setState(() => saving = true);
    try {
      await repo!.save(id, originalUid, selected);
    } catch (_) {
      if (mounted && uid == originalUid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).bizSaveError)),
        );
      }
    } finally {
      if (mounted && uid == originalUid) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant,
        l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    final addressAr = l.localeName.startsWith('ar') ? r.text('addressAr') : '';
    final address = addressAr.isNotEmpty ? addressAr : r.location;
    final listingPhoto = r.cover.isEmpty ? restaurantListingPhotos[r.id] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 2.15,
            child: Stack(
              fit: StackFit.expand,
              children: [
                InkWell(
                  onTap:
                      widget.onOpen ??
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RestaurantBusinessProfile(id: r.id),
                        ),
                      ),
                  child: listingPhoto != null && widget.imageBuilder == null
                      ? RestaurantListingCover(photo: listingPhoto)
                      : r.cover.isEmpty && widget.imageBuilder == null
                      ? RestaurantCoverPlaceholder(
                          name: r.name,
                          category: r.category,
                        )
                      : (widget.imageBuilder ??
                            (id, fit, width) => restaurantImage(
                              context,
                              id,
                              fit,
                              width,
                            ))(r.cover, BoxFit.cover, 1000),
                ),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: StreamBuilder<bool>(
                    stream: stream,
                    builder: (context, snapshot) => IconButton.filled(
                      tooltip: snapshot.hasError
                          ? l.retry
                          : snapshot.data == true
                          ? l.placesUnsave(r.name)
                          : l.placesSave(r.name),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surface,
                        foregroundColor: scheme.primary,
                      ),
                      onPressed:
                          uid == null ||
                              saving ||
                              (!snapshot.hasData && !snapshot.hasError)
                          ? null
                          : snapshot.hasError
                          ? () =>
                                setState(() => stream = repo!.saved(r.id, uid!))
                          : () => save(snapshot.data != true),
                      icon: saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              snapshot.hasError
                                  ? Icons.refresh
                                  : snapshot.data == true
                                  ? Icons.bookmark
                                  : Icons.bookmark_border,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap:
              widget.onOpen ??
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RestaurantBusinessProfile(id: r.id),
                ),
              ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  RestaurantLogo(
                    r,
                    size: 32,
                    radius: 8,
                    decodeWidth: 120,
                    imageBuilder: widget.imageBuilder,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text:
                            Localizations.localeOf(context).languageCode ==
                                    'ar' &&
                                r.arabicName.isNotEmpty
                            ? r.arabicName
                            : r.name,
                        children: [
                          if (r.verified)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 6,
                                ),
                                child: Tooltip(
                                  message: l.rpVerified,
                                  child: Icon(
                                    Icons.verified,
                                    color: scheme.primary,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              RestaurantRating(r.customerRating),
              if (r.category.isNotEmpty)
                Text(
                  r.category,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              if (address.isNotEmpty)
                Text(
                  address,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
