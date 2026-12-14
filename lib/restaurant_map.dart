import 'restaurant_rating.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;

import 'brand_icons.dart';
import 'business.dart';
import 'l10n/app_localizations.dart';
import 'product_telemetry.dart';
import 'restaurant_actions.dart';
import 'restaurant_directions.dart';
import 'restaurant_catalog.dart';
import 'restaurant_discovery_filters.dart';
import 'restaurant_logo.dart';
import 'restaurant_map_data.dart';
import 'restaurant_map_surface.dart';
import 'restaurant_profile_repository.dart';
import 'widgets.dart';

class RestaurantMap extends StatefulWidget {
  const RestaurantMap({
    super.key,
    required this.query,
    required this.category,
    this.source,
    required this.onBrowse,
    this.catalog,
    this.tileProvider,
    this.openDirections = launchRestaurantDirections,
    this.openProfile,
    this.filters = noRestaurantFilters,
  }) : assert(catalog != null || source != null);

  final String query, category;
  final RestaurantMapSource? source;
  final RestaurantCatalog? catalog;
  final VoidCallback onBrowse;
  final TileProvider? tileProvider;
  final Future<bool> Function(Uri) openDirections;
  final void Function(String)? openProfile;
  final RestaurantFilters filters;

  @override
  State<RestaurantMap> createState() => _RestaurantMapState();
}

class _RestaurantMapState extends State<RestaurantMap>
    with AutomaticKeepAliveClientMixin {
  late Stream<RestaurantMapSnapshot>? _source = widget.source?.call();
  final _preview = GlobalKey();
  String? _selected;
  bool _openingDirections = false;
  List<RestaurantProfileData>? _lastRows;
  (String, String, RestaurantFilters, int)? _lastFilters;
  late ({List<RestaurantMapPin> pins, int matches}) _results;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(RestaurantMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _source = widget.source?.call();
      _selected = null;
    }
  }

  Future<void> _select(RestaurantMapPin pin) async {
    final RestaurantProfileData? restaurant;
    if (pin.restaurants.length == 1) {
      restaurant = pin.restaurants.single;
    } else {
      restaurant = await showModalBottomSheet<RestaurantProfileData>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final row in pin.restaurants)
                ListTile(
                  title: Text(_restaurantName(context, row)),
                  subtitle: row.location.isEmpty ? null : Text(row.location),
                  onTap: () => Navigator.pop(context, row),
                ),
            ],
          ),
        ),
      );
    }
    if (!mounted || restaurant == null) return;
    ProductTelemetry.instance.log(ProductEvent.mapMarkerSelected);
    final id = restaurant.id;
    setState(() => _selected = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_preview.currentContext case final preview?) {
        Scrollable.ensureVisible(
          preview,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: MediaQuery.disableAnimationsOf(preview)
              ? Duration.zero
              : const Duration(milliseconds: 180),
        );
      }
    });
  }

  void _view(String id) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (widget.openProfile case final open?) {
      open(id);
    } else {
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => RestaurantBusinessProfile(id: id)),
      );
    }
  }

  Future<void> _directions(Uri uri) async {
    if (_openingDirections) return;
    setState(() => _openingDirections = true);
    try {
      if (!await widget.openDirections(uri)) {
        throw StateError('Maps unavailable');
      }
      ProductTelemetry.instance.log(ProductEvent.directionsOpened);
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).rpDirectionsError);
      }
    } finally {
      if (mounted) setState(() => _openingDirections = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = AppLocalizations.of(context);
    final catalog = widget.catalog;
    Widget resultsView(
      BuildContext context,
      AsyncSnapshot<RestaurantMapSnapshot> snapshot,
    ) {
      final data = snapshot.data;
      final rows =
          catalog?.rows ?? data?.restaurants ?? const <RestaurantProfileData>[];
      final now = DateTime.now();
      final filters = (
        widget.query,
        widget.category,
        widget.filters,
        widget.filters.openNow
            ? now.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute
            : 0,
      );
      if (!identical(_lastRows, rows) || _lastFilters != filters) {
        _lastRows = rows;
        _lastFilters = filters;
        _results = filterRestaurantMap(
          rows,
          widget.query,
          widget.category,
          filters: widget.filters,
          now: now,
        );
      }
      final results = _results;
      final pinnedCount = results.pins.fold(
        0,
        (count, pin) => count + pin.restaurants.length,
      );
      final unpinnedCount = results.matches - pinnedCount;
      final mixedCoverage = pinnedCount > 0 && unpinnedCount > 0;
      final selectedPin = results.pins
          .where((pin) => pin.contains(_selected))
          .firstOrNull;
      final selected = selectedPin?.restaurants
          .where((row) => row.id == _selected)
          .firstOrNull;
      if (selected == null) _selected = null;
      final failed = catalog?.failed ?? snapshot.hasError;
      final cached = catalog?.cached ?? data?.fromCache ?? false;
      final loading = catalog?.loading ?? (data == null && !failed);
      final partial = catalog != null && !catalog.complete;
      final String? status = failed
          ? l.mapRestaurantsError
          : cached
          ? l.mapCachedRestaurants
          : partial
          ? loading
                ? null
                : l.placesSearchPartial
          : data == null && catalog == null
          ? null
          : results.matches == 0
          ? (widget.filters == noRestaurantFilters
                ? l.mapNoResults
                : l.discoveryFiltersEmpty)
          : results.pins.isEmpty
          ? l.mapNoPins
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RestaurantMapSurface(
            pins: results.pins,
            selected: _selected,
            onPin: _select,
            onDismiss: () {
              if (_selected != null) setState(() => _selected = null);
            },
            tileProvider: widget.tileProvider,
          ),
          if (loading && catalog?.refreshing != true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                semanticsLabel: l.mapLoadingRestaurants,
              ),
            ),
          if (selected != null)
            Padding(
              key: _preview,
              padding: const EdgeInsets.only(top: 10),
              child: _RestaurantMapPreview(
                restaurant: selected,
                onOpen: () => _view(selected.id),
                onDismiss: () => setState(() => _selected = null),
                onDirections: switch (selected.directionsUri) {
                  final uri? when !_openingDirections => () => _directions(uri),
                  _ => null,
                },
              ),
            ),
          if (status != null || mixedCoverage)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (status != null)
                    Text(status, style: Theme.of(context).textTheme.bodySmall),
                  if (failed || cached || (partial && !loading))
                    TextButton(
                      onPressed: catalog == null
                          ? () =>
                                setState(() => _source = widget.source?.call())
                          : () => catalog.loadMore(batches: 3),
                      child: Text(failed || cached ? l.retry : l.placesMore),
                    ),
                  if (mixedCoverage)
                    Text(
                      l.mapMatchesWithoutPins(unpinnedCount),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (results.pins.isEmpty || mixedCoverage)
                    TextButton(
                      onPressed: widget.onBrowse,
                      child: Text(l.mapBrowseRestaurants),
                    ),
                ],
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: catalog == null
          ? StreamBuilder<RestaurantMapSnapshot>(
              stream: _source,
              builder: resultsView,
            )
          : ListenableBuilder(
              listenable: catalog,
              builder: (context, _) =>
                  resultsView(context, const AsyncSnapshot.nothing()),
            ),
    );
  }
}

String _restaurantName(BuildContext context, RestaurantProfileData restaurant) {
  final arabic = restaurant.text('nameAr');
  return Localizations.localeOf(context).languageCode == 'ar' &&
          arabic.isNotEmpty
      ? arabic
      : restaurant.name;
}

class _RestaurantMapPreview extends StatelessWidget {
  const _RestaurantMapPreview({
    required this.restaurant,
    required this.onOpen,
    required this.onDismiss,
    required this.onDirections,
  });

  final RestaurantProfileData restaurant;
  final VoidCallback onOpen, onDismiss;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final addressAr = restaurant.text('addressAr');
    final address =
        Localizations.localeOf(context).languageCode == 'ar' &&
            addressAr.isNotEmpty
        ? addressAr
        : restaurant.location;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RestaurantLogo(
                  restaurant,
                  size: 44,
                  radius: 10,
                  decodeWidth: 132,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _restaurantName(context, restaurant),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      RestaurantRating(restaurant.customerRating),
                      if (restaurant.category.isNotEmpty)
                        Text(
                          restaurant.category,
                          style: theme.textTheme.bodySmall,
                        ),
                      if (address.isNotEmpty)
                        Text(
                          address,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.mapClosePreview,
                  onPressed: onDismiss,
                  icon: const BrandIcon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 4),
            RestaurantActions(
              children: [
                RestaurantAction(
                  primary: true,
                  onPressed: onOpen,
                  label: l.mapViewRestaurant,
                ),
                if (restaurant.directionsUri != null)
                  RestaurantAction(
                    onPressed: onDirections,
                    icon: Icons.directions_outlined,
                    label: l.rpDirections,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
