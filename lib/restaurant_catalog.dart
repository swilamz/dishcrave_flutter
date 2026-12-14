import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'restaurant_profile_repository.dart';

typedef RestaurantCatalogPage = ({
  List<RestaurantProfileData> rows,
  bool cached,
  String? next,
});

/// One paged catalog per discovery session. Filters operate on the loaded
/// catalog, with explicit coverage when there are more pages or only cache.
class RestaurantCatalog extends ChangeNotifier {
  RestaurantCatalog(this._read);

  factory RestaurantCatalog.firestore(
    FirebaseFirestore db, {
    bool claimableOnly = false,
  }) => RestaurantCatalog((after, limit) async {
    final collection = db.collection('publicRestaurants');
    final listings =
        (claimableOnly
                ? collection.where('claimable', isEqualTo: true)
                : collection)
            .orderBy(FieldPath.documentId);
    final query = after == null ? listings : listings.startAfter([after]);
    final page = await query
        .limit(limit)
        .get()
        .timeout(const Duration(seconds: 15));
    return (
      rows: [
        for (final row in page.docs)
          RestaurantProfileData.public(row.id, row.data()),
      ],
      cached: page.metadata.isFromCache,
      next: page.docs.length == limit ? page.docs.last.id : null,
    );
  });

  static const pageSize = 32;
  static const _automaticSearchPages = 4;
  final Future<RestaurantCatalogPage> Function(String? after, int limit) _read;
  List<RestaurantProfileData>? _rows;
  String? _cursor;
  final _seenCursors = <String>{};
  Timer? _openingClock;
  int _searchPagesLeft = 0;
  bool _searching = false;
  bool _loading = false,
      _cached = false,
      _complete = false,
      _failed = false,
      _disposed = false;

  List<RestaurantProfileData>? get rows => _rows;
  bool get loading => _loading;
  bool _pulling = false;
  bool get refreshing => _loading && _pulling;
  bool get cached => _cached;
  bool get complete => _complete;
  bool get failed => _failed;

  /// Search and filters share the same forward cursor. A search session gets
  /// one bounded look-ahead, even when the text changes while it is loading.
  void setSearching(bool searching) {
    if (_disposed || _searching == searching) return;
    _searching = searching;
    _searchPagesLeft = searching && !_complete && !_failed && !_cached
        ? _automaticSearchPages
        : 0;
    if (_searchPagesLeft > 0) unawaited(_loadMore(batches: 0));
  }

  void watchOpeningTimes(bool watch) {
    _openingClock?.cancel();
    _openingClock = watch
        ? Timer.periodic(const Duration(minutes: 1), (_) => notifyListeners())
        : null;
  }

  // The scroll view owns the spinner for the entire paged refresh.
  Future<void> pullToRefresh() async {
    if (_disposed || _loading || _pulling) return;
    _pulling = true;
    try {
      await refresh();
    } finally {
      _pulling = false;
    }
  }

  Future<void> refresh() async {
    if (_disposed || _loading) return;
    // All discovery surfaces use refresh for their Retry action. Continue
    // from the last server-confirmed cursor rather than rereading its prefix
    // or replacing already-loaded results after a late-page failure.
    if (_failed || _cached) {
      await loadMore(batches: 3);
      return;
    }
    _complete = false;
    _cursor = null;
    _seenCursors.clear();
    await loadMore(batches: 3);
  }

  Future<void> loadMore({int batches = 1}) =>
      _loadMore(batches: batches.clamp(1, 4));

  Future<void> _loadMore({required int batches}) async {
    if (_disposed || _loading || _complete) return;
    _loading = true;
    _failed = false;
    notifyListeners();
    try {
      for (
        var batch = 0;
        batch < _automaticSearchPages &&
            (batch < batches || _searchPagesLeft > 0) &&
            !_complete;
        batch++
      ) {
        if (_searchPagesLeft > 0) _searchPagesLeft--;
        final page = await _read(_cursor, pageSize);
        if (_disposed) return;
        _cached = page.cached;
        if (_cached) {
          if (_cursor == null) _rows = _visible(page.rows);
          _searchPagesLeft = 0;
          break;
        }
        if (page.next != null &&
            (page.next == _cursor || _seenCursors.contains(page.next))) {
          throw StateError('The discovery cursor did not advance.');
        }
        final byId = <String, RestaurantProfileData>{
          if (_cursor != null)
            for (final row in _rows ?? const <RestaurantProfileData>[])
              row.id: row,
          for (final row in _visible(page.rows)) row.id: row,
        };
        _rows = List.unmodifiable(byId.values);
        if (page.next case final next?) _seenCursors.add(next);
        _cursor = page.next;
        _complete = page.next == null;
        notifyListeners();
      }
    } catch (_) {
      _searchPagesLeft = 0;
      if (!_disposed) _failed = true;
    } finally {
      // Repeated search toggles during an in-flight read cannot extend a
      // single automatic burst beyond four pages.
      _searchPagesLeft = 0;
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  List<RestaurantProfileData> _visible(List<RestaurantProfileData> rows) =>
      List.unmodifiable(
        rows.where((row) => row.discoverable && row.name.isNotEmpty),
      );

  @override
  void dispose() {
    _disposed = true;
    _openingClock?.cancel();
    super.dispose();
  }
}
