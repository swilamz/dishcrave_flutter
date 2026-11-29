import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show TileProvider;

import 'brand_icons.dart';
import 'business.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_directions.dart';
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
    required this.source,
    required this.onBrowse,
    this.tileProvider,
    this.openDirections = launchRestaurantDirections,
    this.openProfile,
  });

  final String query, category;
  final RestaurantMapSource source;
  final VoidCallback onBrowse;
  final TileProvider? tileProvider;
  final Future<bool> Function(Uri) openDirections;
  final void Function(String)? openProfile;

  @override
  State<RestaurantMap> createState() => _RestaurantMapState();
}

class _RestaurantMapState extends State<RestaurantMap>
    with AutomaticKeepAliveClientMixin {
  late Stream<RestaurantMapSnapshot> _source = widget.source();
  final _preview = GlobalKey();
  String? _selected;
  bool _openingDirections = false;
  List<RestaurantProfileData>? _lastRows;
  (String, String)? _lastFilters;
  late ({List<RestaurantMapPin> pins, int matches}) _results;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(RestaurantMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _source = widget.source();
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: StreamBuilder<RestaurantMapSnapshot>(
        stream: _source,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final rows = data?.restaurants ?? const <RestaurantProfileData>[];
          final filters = (widget.query, widget.category);
          if (!identical(_lastRows, rows) || _lastFilters != filters) {
            _lastRows = rows;
            _lastFilters = filters;
            _results = filterRestaurantMap(rows, widget.query, widget.category);
          }
          final results = _results;
          final selectedPin = results.pins
              .where((pin) => pin.contains(_selected))
              .firstOrNull;
          final selected = selectedPin?.restaurants
              .where((row) => row.id == _selected)
              .firstOrNull;
          if (selected == null) _selected = null;
          final String? status = snapshot.hasError
              ? l.mapRestaurantsError
              : data == null
              ? null
              : data.fromCache
              ? l.mapCachedRestaurants
              : results.matches == 0
              ? l.mapNoResults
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
              if (data == null && !snapshot.hasError)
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
                      final uri? when !_openingDirections => () => _directions(
                        uri,
                      ),
                      _ => null,
                    },
                  ),
                ),
              if (status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        status,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (snapshot.hasError)
                        TextButton(
                          onPressed: () =>
                              setState(() => _source = widget.source()),
                          child: Text(l.retry),
                        ),
                      if (results.pins.isEmpty)
                        TextButton(
                          onPressed: widget.onBrowse,
                          child: Text(l.mapBrowseRestaurants),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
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
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                FilledButton(
                  onPressed: onOpen,
                  child: Text(l.mapViewRestaurant),
                ),
                if (restaurant.directionsUri != null)
                  OutlinedButton.icon(
                    onPressed: onDirections,
                    icon: const BrandIcon(Icons.directions_outlined),
                    label: Text(l.rpDirections),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
