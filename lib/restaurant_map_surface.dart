import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_coordinates.dart';
import 'restaurant_map_data.dart';

const _publicTiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _tileUrl = String.fromEnvironment(
  'MAP_TILE_URL',
  defaultValue: kReleaseMode ? '' : _publicTiles,
);
const _attribution = String.fromEnvironment(
  'MAP_TILE_ATTRIBUTION',
  defaultValue: _tileUrl == _publicTiles ? '© OpenStreetMap contributors' : '',
);
const _attributionUrl = String.fromEnvironment(
  'MAP_TILE_ATTRIBUTION_URL',
  defaultValue: _tileUrl == _publicTiles
      ? 'https://www.openstreetmap.org/copyright'
      : '',
);
const _userAgent = String.fromEnvironment(
  'MAP_TILE_USER_AGENT',
  defaultValue: 'Dishcrave/1.0 (com.dishcrave.dishcraveFlutter)',
);

bool _https(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

/// Platform-agnostic inputs and callbacks isolate FlutterMap and tile policy here.
class RestaurantMapSurface extends StatefulWidget {
  const RestaurantMapSurface({
    super.key,
    required this.pins,
    required this.selected,
    required this.onPin,
    required this.onDismiss,
    this.tileProvider,
    this.passport = false,
  });

  final bool passport;
  final List<RestaurantMapPin> pins;
  final String? selected;
  final ValueChanged<RestaurantMapPin> onPin;
  final VoidCallback onDismiss;
  final TileProvider? tileProvider;

  @override
  State<RestaurantMapSurface> createState() => _RestaurantMapSurfaceState();
}

class _RestaurantMapSurfaceState extends State<RestaurantMapSurface> {
  final _camera = MapController();
  final _retryTiles = StreamController<void>.broadcast();
  final _tileError = ValueNotifier(false);
  bool _ready = false;
  late bool _cameraChosen;
  late MarkerLayer _markerLayer;

  @override
  void initState() {
    super.initState();
    _cameraChosen = widget.pins.isNotEmpty;
    _markerLayer = _buildMarkers();
  }

  bool get _hasTiles =>
      widget.tileProvider != null ||
      (_https(_tileUrl) &&
          ['{z}', '{x}', '{y}'].every(_tileUrl.contains) &&
          _attribution.isNotEmpty &&
          _https(_attributionUrl));

  late final TileLayer? _tiles = !_hasTiles
      ? null
      : TileLayer(
          urlTemplate: _tileUrl,
          tileProvider:
              widget.tileProvider ??
              NetworkTileProvider(
                headers: {'User-Agent': _userAgent},
                attemptDecodeOfHttpErrorResponses: false,
              ),
          userAgentPackageName: 'com.dishcrave.dishcraveFlutter',
          panBuffer: 0,
          keepBuffer: 1,
          reset: _retryTiles.stream,
          tileDisplay: const TileDisplay.instantaneous(),
          evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
          errorTileCallback: (_, error, _) {
            if (!mounted || _tileError.value) return;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _tileError.value = true;
            });
            WidgetsBinding.instance.ensureVisualUpdate();
          },
        );

  LatLng _point(RestaurantCoordinates p) => LatLng(p.latitude, p.longitude);
  LatLng get _city => _point(RestaurantCoordinates.alexandria);

  CameraFit? get _fit => widget.pins.length < 2
      ? null
      : CameraFit.coordinates(
          coordinates: widget.pins.map((pin) => _point(pin.position)).toList(),
          padding: const EdgeInsets.all(54),
          maxZoom: 15,
        );

  void _resetCamera() {
    if (!_ready) return;
    _cameraChosen = true;
    final fit = _fit;
    if (fit != null) {
      _camera.fitCamera(fit);
    } else if (widget.pins case [final pin]) {
      _camera.move(_point(pin.position), 15);
    } else {
      _camera.move(_city, 12);
    }
  }

  @override
  void didUpdateWidget(RestaurantMapSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.pins, oldWidget.pins) ||
        widget.passport != oldWidget.passport ||
        widget.selected != oldWidget.selected) {
      _markerLayer = _buildMarkers();
    }
    if (!_cameraChosen && widget.pins.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_cameraChosen && widget.pins.isNotEmpty) _resetCamera();
      });
    }
  }

  MarkerLayer _buildMarkers() => MarkerLayer(
    markers: [
      for (final pin in widget.pins)
        Marker(
          point: _point(pin.position),
          width: 48,
          height: 48,
          alignment: const Alignment(0, -.72),
          child: _PinButton(
            passport: widget.passport,
            pin: pin,
            selected: pin.contains(widget.selected),
            onTap: () => widget.onPin(pin),
          ),
        ),
    ],
  );

  void _zoom(double amount) {
    if (!_ready) return;
    _cameraChosen = true;
    final view = _camera.camera;
    _camera.move(view.center, (view.zoom + amount).clamp(3.0, 18.0));
  }

  @override
  void dispose() {
    _retryTiles.close();
    _tileError.dispose();
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final controlColor = theme.brightness == Brightness.dark
        ? scheme.onSurface
        : brandTeal;
    final tiles = _tiles;
    final solo = widget.pins.length == 1 ? widget.pins.single : null;
    return Column(
      children: [
        SizedBox(
          height: widget.passport
              ? 280
              : (MediaQuery.sizeOf(context).height * .45).clamp(350.0, 430.0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: FlutterMap(
                    mapController: _camera,
                    options: MapOptions(
                      initialCenter: solo == null
                          ? _city
                          : _point(solo.position),
                      initialZoom: solo == null ? 12 : 15,
                      initialCameraFit: _fit,
                      minZoom: 3,
                      maxZoom: 18,
                      backgroundColor: scheme.surfaceContainerHighest,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onMapReady: () => _ready = true,
                      onPositionChanged: (_, gesture) {
                        if (gesture) _cameraChosen = true;
                      },
                      onTap: (_, _) => widget.onDismiss(),
                    ),
                    children: [
                      if (tiles != null)
                        if (theme.brightness == Brightness.dark)
                          ColorFiltered(
                            colorFilter: const ColorFilter.mode(
                              Colors.black38,
                              BlendMode.srcATop,
                            ),
                            child: tiles,
                          )
                        else
                          tiles,
                      _markerLayer,
                    ],
                  ),
                ),
                if (tiles != null && _attribution.isNotEmpty)
                  PositionedDirectional(
                    start: 8,
                    end: 8,
                    bottom: 6,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Material(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            try {
                              await launchUrl(
                                Uri.parse(_attributionUrl),
                                mode: LaunchMode.externalApplication,
                              );
                            } catch (_) {
                              // The visible attribution is always present.
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            child: Text(
                              _attribution,
                              style: theme.textTheme.labelSmall,
                              textDirection: TextDirection.ltr,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: l.mapZoomOut,
                icon: BrandIcon(Icons.remove, color: controlColor),
                onPressed: () => _zoom(-1),
              ),
              IconButton(
                tooltip: l.mapZoomIn,
                icon: BrandIcon(Icons.add, color: controlColor),
                onPressed: () => _zoom(1),
              ),
              IconButton(
                tooltip: l.mapReset,
                icon: BrandIcon(
                  Icons.center_focus_strong_outlined,
                  color: controlColor,
                ),
                onPressed: _resetCamera,
              ),
            ],
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: _tileError,
          builder: (context, failed, _) => !_hasTiles || failed
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        l.mapTilesUnavailable,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (_hasTiles)
                        TextButton(
                          onPressed: () {
                            _tileError.value = false;
                            _retryTiles.add(null);
                          },
                          child: Text(l.retry),
                        ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _PinButton extends StatelessWidget {
  final bool passport;
  const _PinButton({
    required this.passport,
    required this.pin,
    required this.selected,
    required this.onTap,
  });
  final RestaurantMapPin pin;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final row = pin.restaurants.first;
    final localizedName = row.text('nameAr');
    final name =
        Localizations.localeOf(context).languageCode == 'ar' &&
            localizedName.isNotEmpty
        ? localizedName
        : row.name;
    final label = pin.restaurants.length == 1
        ? name
        : l.mapGroupedPins(pin.restaurants.length);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('restaurant-map-pin-${row.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (passport)
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xffac4225) : brandTeal,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: pin.restaurants.length == 1
                      ? const Icon(
                          Icons.approval_outlined,
                          color: Colors.white,
                          size: 18,
                        )
                      : null,
                )
              else ...[
                const Icon(Icons.location_on, size: 44, color: Colors.white),
                Icon(
                  Icons.location_on,
                  size: 37,
                  color: selected ? scheme.tertiary : brandTeal,
                ),
              ],
              if (pin.restaurants.length > 1)
                Positioned(
                  top: 10,
                  child: Text(
                    '${pin.restaurants.length}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.black, blurRadius: 3)],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
