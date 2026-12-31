import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'social_models.dart';

enum FeedDirection { older, newer }

/// Keep the full server timestamp, including the precision lost by DateTime.
@immutable
class FeedCursor implements Comparable<FeedCursor> {
  const FeedCursor(this.seconds, this.nanoseconds, this.id);

  final int seconds, nanoseconds;
  final String id;

  @override
  int compareTo(FeedCursor other) {
    final secondsOrder = seconds.compareTo(other.seconds);
    if (secondsOrder != 0) return secondsOrder;
    final nanosOrder = nanoseconds.compareTo(other.nanoseconds);
    if (nanosOrder != 0) return nanosOrder;
    final left = utf8.encode(id), right = utf8.encode(other.id);
    for (var i = 0; i < math.min(left.length, right.length); i++) {
      final order = left[i].compareTo(right[i]);
      if (order != 0) return order;
    }
    return left.length.compareTo(right.length);
  }
}

typedef FeedEntry = ({FeedCursor cursor, FoodPost post});

abstract interface class FeedSource {
  Future<List<FeedEntry>> fetch(
    FeedDirection direction,
    FeedCursor? boundary,
    int limit, {
    bool cached = false,
  });

  /// A bounded signal for posts newer than the current head.
  Stream<bool> watchNewer(FeedCursor? head);
}

class _SourceCursor {
  _SourceCursor(this.source, this.boundary);

  final FeedSource source;
  FeedCursor? boundary;
  final buffered = ListQueue<FeedEntry>();
  bool exhausted = false;
}

/// Each participating source must expose its next row or prove exhaustion before
/// a winner can be chosen. IDs shared by overlapping queries leave together.
class _FeedPager {
  _FeedPager(
    List<FeedSource> sources,
    this.direction, {
    this.pageSize = 12,
    FeedCursor? boundary,
  }) : _sources = sources.map((s) => _SourceCursor(s, boundary)).toList();

  final FeedDirection direction;
  final int pageSize;
  final List<_SourceCursor> _sources;
  final _pending = <FeedEntry>[];
  var cancelled = false;
  int documentRows = 0, queryCount = 0;
  bool get hasMore =>
      _pending.isNotEmpty ||
      _sources.any((s) => !s.exhausted || s.buffered.isNotEmpty);

  int _compare(FeedCursor left, FeedCursor right) =>
      (direction == FeedDirection.older ? -1 : 1) * left.compareTo(right);

  Future<void> _fill(_SourceCursor state, int limit) async {
    queryCount++;
    final rows = await state.source.fetch(direction, state.boundary, limit);
    if (cancelled) return;
    documentRows += rows.length;
    state.exhausted = rows.length < limit;
    if (rows.isNotEmpty) {
      state.boundary = rows.last.cursor;
      state.buffered.addAll(rows);
    }
  }

  Future<List<FeedEntry>> next() async {
    // Single-source input reads one extra row to detect an exact page ending.
    final batch = _sources.length == 1
        ? pageSize + 1
        : (pageSize / _sources.length).ceil().clamp(3, 6);
    while (!cancelled && _pending.length < pageSize + 1) {
      final missing = _sources
          .where((s) => !s.exhausted && s.buffered.isEmpty)
          .toList();
      for (var start = 0; start < missing.length && !cancelled; start += 6) {
        await Future.wait(
          missing.skip(start).take(6).map((s) => _fill(s, batch)),
        );
      }
      if (cancelled) return const [];
      _SourceCursor? winner;
      for (final cursor in _sources) {
        if (cursor.buffered.isEmpty) continue;
        if (winner == null ||
            _compare(
                  cursor.buffered.first.cursor,
                  winner.buffered.first.cursor,
                ) <
                0) {
          winner = cursor;
        }
      }
      if (winner == null) break;
      final row = winner.buffered.first;
      for (final cursor in _sources) {
        if (cursor.buffered.isNotEmpty &&
            _compare(cursor.buffered.first.cursor, row.cursor) == 0) {
          cursor.buffered.removeFirst();
        }
      }
      _pending.add(row);
    }
    if (cancelled) return const [];
    final rows = _pending.take(pageSize).toList();
    _pending.removeRange(0, rows.length);
    return rows;
  }
}

/// One account-scoped sliding timeline. Its UI binds directly to this notifier,
/// so fetching older pages does not rebuild the rest of the social shell.
class FeedTimeline extends ChangeNotifier {
  FeedTimeline({
    required this.name,
    this.pageSize = 12,
    this.capacity = 192,
    this.liveSourceLimit = 8,
    this.connectionError = _neverOffline,
    this.watchPost,
    this.onPreviewChanged,
    this.accessDenied = _neverOffline,
  }) : assert(pageSize > 0 && capacity >= pageSize * 2);

  final String name;
  final int pageSize, capacity, liveSourceLimit;
  final bool Function(Object) connectionError, accessDenied;
  final void Function(List<FeedEntry>, {required bool confirmed})?
  onPreviewChanged;

  void _savePreview({bool confirmed = false}) {
    if (onPreviewChanged == null || hasNewer) return;
    final visible = _posts.take(pageSize).toSet();
    onPreviewChanged!(
      _rows.where((e) => visible.contains(e.post)).toList(),
      confirmed: confirmed,
    );
  }

  final Stream<FoodPost?> Function(String)? watchPost;
  static bool _neverOffline(Object _) => false;

  List<FeedSource> _sources = const [];
  List<FeedEntry> _rows = const [];
  List<FoodPost> _posts = const [];
  Set<String> _blockedAuthors = const {};
  final _headSubscriptions = <StreamSubscription<bool>>[];
  final _visibleSubscriptions = <String, StreamSubscription<FoodPost?>>{};
  final _newerSources = <FeedSource>{};
  _FeedPager? _older, _newer, _initial;
  Map<String, FoodPost?>? _postsChangedDuringRefresh;
  Future<void>? _refreshRequest, _pageRequest;
  var _generation = 0;
  var _initialized = false;
  var _disposed = false;
  var _headHint = false;
  List<FoodPost> get posts => _posts;
  bool get hasHiddenPosts => _rows.length != _posts.length;
  bool get allLoadedPostsHidden => _posts.isEmpty && hasHiddenPosts;

  void setBlockedAuthors(Set<String> authors) {
    if (setEquals(_blockedAuthors, authors)) return;
    _blockedAuthors = Set.unmodifiable(authors);
    _replace(_rows);
    if (hasNewer) {
      // The cached head has scrolled out of memory, so it cannot be filtered.
      onPreviewChanged?.call(const [], confirmed: false);
    } else {
      _savePreview();
    }
    _notify();
  }

  /// Only the uninterrupted window starting at the newest loaded post can
  /// seed another chronological preview without leaving a gap.
  List<FeedEntry> leadingEntries(int limit) => !_initialized || hasNewer
      ? const []
      : _rows.take(limit).toList(growable: false);
  bool loadingInitial = true;
  bool loadingOlder = false;
  bool loadingNewer = false;
  bool refreshing = false;
  bool offline = false;
  Object? initialError, olderError, newerError, refreshError;
  bool get hasOlder => _older?.hasMore ?? false;
  bool get hasNewer => _newer?.hasMore ?? false;
  bool get newPostsAvailable => _headHint || _newerSources.isNotEmpty;

  Future<void> setSources(
    List<FeedSource> sources, {
    bool Function(FoodPost)? keep,
    List<FeedEntry> preview = const [],
  }) {
    _invalidate();
    _sources = List.unmodifiable(sources);
    _replace(
      keep == null
          ? preview.take(pageSize).toList()
          : _rows.where((e) => keep(e.post)).toList(),
    );
    _initialized = false;
    initialError = olderError = newerError = refreshError = null;
    offline = false;
    if (preview.isNotEmpty && _posts.isNotEmpty) {
      return _refreshRequest ??= _refresh(previewHead: _posts.first.id);
    }
    return refresh();
  }

  Future<void> refresh() {
    if (_disposed) return Future.value();
    return _refreshRequest ??= _refresh();
  }

  void sourceFailed(Object error) {
    if (_disposed) return;
    _invalidate();
    loadingInitial = false;
    offline = connectionError(error);
    if (_rows.isEmpty) {
      initialError = error;
    } else {
      refreshError = error;
    }
    _notify();
  }

  Future<void> _refresh({String? previewHead}) async {
    final generation = _generation;
    final pendingPage = _pageRequest;
    if (loadingOlder) _older?.cancelled = true;
    if (loadingNewer) _newer?.cancelled = true;
    loadingOlder = loadingNewer = false;
    final initial = !_initialized && _rows.isEmpty;
    loadingInitial = initial;
    refreshing = !initial;
    initialError = refreshError = null;
    _notify();
    final clock = Stopwatch()..start();
    final page = _FeedPager(_sources, FeedDirection.older, pageSize: pageSize);
    _initial = page;
    final changes = _postsChangedDuringRefresh = {};
    try {
      if (pendingPage != null) await pendingPage;
      if (!_current(generation)) return;
      final rows = await page.next();
      if (!_current(generation)) return;
      _older = page;
      _newer = null;
      _initialized = true;
      offline = false;
      olderError = newerError = null;
      final reconciled = <FeedEntry>[];
      for (final row in rows) {
        final id = row.post.id;
        final changed = changes[id];
        if (changed == null && changes.containsKey(id)) continue;
        reconciled.add(
          changed != null && changed.revision > row.post.revision
              ? (cursor: row.cursor, post: changed)
              : row,
        );
      }
      // Keep the card being read in place when the confirmed page overlaps
      // the preview. The existing New posts action reveals newer arrivals.
      final anchor = previewHead == null
          ? -1
          : reconciled.indexWhere((row) => row.post.id == previewHead);
      if (anchor > 0) reconciled.removeRange(0, anchor);
      _replace(reconciled);
      _savePreview(confirmed: true);
      _connectHead(reconciled.firstOrNull?.cursor, generation);
      if (anchor > 0) _headHint = true;
    } catch (error) {
      if (!_current(generation)) return;
      offline = connectionError(error);
      if (accessDenied(error)) {
        _clearHead();
        _older = _newer = null;
        _initialized = false;
        _replace(const []);
        _savePreview();
        initialError = error;
      } else if (initial) {
        initialError = error;
        if (offline) await _restoreCached(generation);
      } else {
        // A cancelled pager may have consumed results before interruption.
        // Rebuild it from the unchanged resident edge before another attempt.
        if (_older?.cancelled == true) _resetEdge(FeedDirection.older);
        if (_newer?.cancelled == true) _resetEdge(FeedDirection.newer);
        refreshError = error;
      }
    } finally {
      _trace('refresh', clock, page);
      if (_current(generation)) {
        _initial = null;
        _postsChangedDuringRefresh = null;
        _refreshRequest = null;
        loadingInitial = refreshing = false;
        _notify();
      }
    }
  }

  Future<void> _restoreCached(int generation) async {
    List<FeedEntry> cached = const [];
    // Incomplete local query results are display-only. Never advance a cursor
    // past documents the device could have missed while offline.
    for (
      var start = 0;
      start < _sources.length && _current(generation);
      start += 6
    ) {
      final batch = await Future.wait(
        _sources.skip(start).take(6).map((source) async {
          try {
            return await source.fetch(
              FeedDirection.older,
              null,
              pageSize,
              cached: true,
            );
          } catch (_) {
            // A cold cache need not contain a requested query.
            return const <FeedEntry>[];
          }
        }),
      );
      final unique = {
        for (final row in [...cached, ...batch.expand((rows) => rows)])
          row.post.id: row,
      };
      cached =
          (unique.values.toList()..sort((a, b) => b.cursor.compareTo(a.cursor)))
              .take(pageSize)
              .toList();
    }
    if (!_current(generation) || cached.isEmpty) return;
    _replace(cached);
    initialError = null;
  }

  Future<void> loadOlder() => _load(FeedDirection.older);
  Future<void> loadNewer() => _load(FeedDirection.newer);

  Future<void> _load(FeedDirection direction) {
    if (_disposed || refreshing || loadingInitial) return Future.value();
    final pager = direction == FeedDirection.older ? _older : _newer;
    if (pager == null || !pager.hasMore) return Future.value();
    return _pageRequest ??= _loadPage(pager);
  }

  Future<void> _loadPage(_FeedPager pager) async {
    final generation = _generation;
    final older = pager.direction == FeedDirection.older;
    if (older) {
      loadingOlder = true;
      olderError = null;
    } else {
      loadingNewer = true;
      newerError = null;
    }
    _notify();
    final clock = Stopwatch()..start();
    final before = (reads: pager.documentRows, queries: pager.queryCount);
    try {
      final page = await pager.next();
      if (!_current(generation) || pager.cancelled) return;
      offline = false;
      final ids = _rows.map((e) => e.post.id).toSet();
      final added = page.where((e) => ids.add(e.post.id)).toList();
      final combined = older
          ? [..._rows, ...added]
          : [...added.reversed, ..._rows];
      final overflow = combined.length - capacity;
      if (overflow > 0) {
        _replace(
          older ? combined.sublist(overflow) : combined.sublist(0, capacity),
        );
        _resetEdge(older ? FeedDirection.newer : FeedDirection.older);
      } else if (added.isNotEmpty) {
        _replace(combined);
      }
    } catch (error) {
      if (!_current(generation) || pager.cancelled) return;
      offline = connectionError(error);
      if (older) {
        olderError = error;
      } else {
        newerError = error;
      }
    } finally {
      _trace(pager.direction.name, clock, pager, before: before);
      if (_current(generation)) {
        _pageRequest = null;
        loadingOlder = loadingNewer = false;
        _notify();
      }
    }
  }

  void _resetEdge(FeedDirection direction) {
    if (_rows.isEmpty) return;
    final pager = _FeedPager(
      _sources,
      direction,
      pageSize: pageSize,
      boundary: direction == FeedDirection.older
          ? _rows.last.cursor
          : _rows.first.cursor,
    );
    if (direction == FeedDirection.older) {
      _older = pager;
    } else {
      _newer = pager;
    }
  }

  void _connectHead(FeedCursor? head, int generation) {
    _clearHead();
    for (final source in _sources.take(liveSourceLimit)) {
      _headSubscriptions.add(
        source
            .watchNewer(head)
            .listen(
              (updated) {
                if (!_current(generation)) return;
                final changed = updated
                    ? _newerSources.add(source)
                    : _newerSources.remove(source);
                if (changed) _notify();
              },
              onError: (Object _) {
                // An older-page request or refresh is still available if the live
                // indicator is unavailable. Existing server-confirmed rows remain.
              },
            ),
      );
    }
  }

  /// Reconcile an authoritative snapshot from a mounted card without starting
  /// a listener for each historical row.
  void updatePost(String id, FoodPost? post) {
    final index = _rows.indexWhere((e) => e.post.id == id);
    if (index == -1) return;
    final current = _rows[index];
    if (post != null && post.revision <= current.post.revision) return;
    _postsChangedDuringRefresh?[id] = post;
    final updated = [..._rows];
    if (post == null) {
      updated.removeAt(index);
    } else {
      updated[index] = (cursor: current.cursor, post: post);
    }
    _replace(updated);
    _savePreview();
    _notify();
  }

  /// Reuse overlapping visible subscriptions as the viewport advances.
  void observePosts(Set<String> ids) {
    final watch = watchPost;
    if (_disposed || watch == null) return;
    final wanted = ids.take(12).toSet();
    for (final id in _visibleSubscriptions.keys.toList()) {
      if (!wanted.contains(id)) {
        unawaited(_visibleSubscriptions.remove(id)!.cancel());
      }
    }
    final generation = _generation;
    for (final id in wanted) {
      _visibleSubscriptions.putIfAbsent(
        id,
        () => watch(id).listen(
          (post) {
            if (_current(generation)) updatePost(id, post);
          },
          onError: (Object _) {
            // Until the document is confirmed deleted, preserve the loaded card.
          },
        ),
      );
    }
  }

  /// Forward a known newly published post when a query group is outside the
  /// bounded Following live subscriptions.
  void hintNewPosts() {
    if (_headHint || !_initialized) return;
    _headHint = true;
    _notify();
  }

  void _replace(List<FeedEntry> rows) {
    _rows = rows;
    _posts = List.unmodifiable(
      rows
          .map((r) => r.post)
          .where(
            (post) =>
                (post.authorRestaurantId?.isNotEmpty ?? false) ||
                !_blockedAuthors.contains(post.author),
          ),
    );
  }

  bool _current(int generation) => !_disposed && generation == _generation;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _clearHead() {
    for (final subscription in _headSubscriptions) {
      unawaited(subscription.cancel());
    }
    _headSubscriptions.clear();
    _newerSources.clear();
    _headHint = false;
  }

  void _invalidate() {
    _generation++;
    _clearHead();
    for (final subscription in _visibleSubscriptions.values) {
      unawaited(subscription.cancel());
    }
    _visibleSubscriptions.clear();
    _older?.cancelled = true;
    _newer?.cancelled = true;
    _initial?.cancelled = true;
    _older = _newer = _initial = null;
    _postsChangedDuringRefresh = null;
    _refreshRequest = _pageRequest = null;
    loadingOlder = loadingNewer = refreshing = false;
  }

  void clear() {
    _invalidate();
    _sources = const [];
    _blockedAuthors = const {};
    _replace(const []);
    _initialized = false;
    loadingInitial = true;
    offline = false;
    initialError = olderError = newerError = refreshError = null;
    _notify();
  }

  void _trace(
    String operation,
    Stopwatch clock,
    _FeedPager pager, {
    ({int reads, int queries}) before = (reads: 0, queries: 0),
  }) {
    developer.Timeline.instantSync(
      'dishcrave.feed.$operation',
      arguments: {
        'timeline': name,
        'elapsedMicros': clock.elapsedMicroseconds,
        'documentRows': pager.documentRows - before.reads,
        'pageQueries': pager.queryCount - before.queries,
        'residentPosts': _rows.length,
        'headListeners': _headSubscriptions.length,
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    super.dispose();
  }
}
