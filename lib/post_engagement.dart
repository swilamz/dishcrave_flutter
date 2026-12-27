import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'inline_loading.dart';

import 'l10n/app_localizations.dart';
import 'community_reads.dart';
import 'local_media_client.dart';

typedef EngagementTotals = ({int likes, int comments, int revision});
typedef PostEngagementState = ({
  int? likes,
  int? comments,
  bool? liked,
  bool? saved,
  bool failed,
  bool pendingLike,
  bool pendingSave,
});

abstract class PostEngagementDataSource {
  Stream<EngagementTotals?> watchTotals(String postId);
  Future<EngagementTotals> legacyTotals(String postId);
  Stream<bool> watchLike(String postId, String uid);
  Stream<bool> watchSave(String postId, String uid);
  Future<EngagementTotals> setLike(String postId, String uid, bool selected);
  Future<void> setSave(String postId, String uid, bool selected);
}

class FirestorePostEngagementDataSource extends PostEngagementDataSource {
  FirestorePostEngagementDataSource(this.db, this.media);

  final FirebaseFirestore db;
  final LocalMediaClient media;

  @override
  Stream<EngagementTotals?> watchTotals(String postId) => _summary(db, postId)
      .snapshots(includeMetadataChanges: true)
      .where((event) => event.exists || !event.metadata.isFromCache)
      .map((event) => _decodeTotals(event.data()))
      .distinct();

  @override
  Future<EngagementTotals> legacyTotals(String postId) =>
      _legacyTotals(db, postId, media);

  @override
  Stream<bool> watchLike(String postId, String uid) => _watchEdge(
    db.collection('postInteractions').doc('${uid}_${postId}_like'),
  );

  @override
  Stream<bool> watchSave(String postId, String uid) =>
      _watchEdge(_savedPost(db, postId, uid));

  Stream<bool> _watchEdge(DocumentReference<Map<String, dynamic>> ref) => ref
      .snapshots(includeMetadataChanges: true)
      .where(
        (event) =>
            !event.metadata.hasPendingWrites &&
            (event.exists || !event.metadata.isFromCache),
      )
      .map((event) => event.exists)
      .distinct();

  @override
  Future<EngagementTotals> setLike(
    String postId,
    String uid,
    bool selected,
  ) async {
    final result = await media.socialRequest(
      '/v1/posts/$postId/like',
      {'selected': selected},
      method: 'PUT',
      expectedUid: uid,
    );
    final totals = _decodeTotals(result);
    if (totals == null || result['selected'] != selected) {
      throw const MediaFailure('The like response was incomplete.');
    }
    return totals;
  }

  @override
  Future<void> setSave(String postId, String uid, bool selected) {
    if (media.userId != uid) {
      throw const MediaFailure('Please sign in again.');
    }
    final ref = _savedPost(db, postId, uid);
    return selected
        ? ref.set({'createdAt': FieldValue.serverTimestamp()})
        : ref.delete();
  }
}

DocumentReference<Map<String, dynamic>> _savedPost(
  FirebaseFirestore db,
  String postId,
  String uid,
) => db.collection('users').doc(uid).collection('savedPosts').doc(postId);

DocumentReference<Map<String, dynamic>> _summary(
  FirebaseFirestore db,
  String id,
) => db.collection('posts').doc(id).collection('engagement').doc('summary');

EngagementTotals? _decodeTotals(Map<String, dynamic>? data) {
  final likes = data?['likes'];
  final comments = data?['comments'];
  final revision = data?['revision'];
  return likes is int &&
          likes >= 0 &&
          comments is int &&
          comments >= 0 &&
          revision is int &&
          revision >= 0
      ? (likes: likes, comments: comments, revision: revision)
      : null;
}

Future<EngagementTotals> _legacyTotals(
  FirebaseFirestore db,
  String id,
  LocalMediaClient media,
) async {
  final results = await Future.wait<int?>([
    db
        .collection('postInteractions')
        .where('postId', isEqualTo: id)
        .where('kind', isEqualTo: 'like')
        .count()
        .get()
        .then((v) => v.count),
    media.communityCount({'kind': 'commentCount', 'parent': id}),
  ]);
  final likes = results[0];
  final comments = results[1];
  if (likes == null || comments == null) {
    throw const MediaFailure('Could not load post engagement.');
  }
  return (likes: likes, comments: comments, revision: -1);
}

/// Shares three small live documents per mounted post across repeated cards.
/// Detached entries retain their last state briefly without holding listeners.
class PostEngagementController {
  PostEngagementController(
    this.source, {
    this.maxLivePosts = 24,
    this.maxCachedPosts = 64,
  }) : assert(maxLivePosts > 0),
       assert(maxCachedPosts >= 0);

  final PostEngagementDataSource source;
  final int maxLivePosts, maxCachedPosts;
  final _entries = <(String, String), PostEngagementEntry>{};
  String? _uid;

  /// Paint a returning card before the viewport reattaches its live listeners.
  PostEngagementState? cachedState(String postId, String uid) =>
      _entries[(uid, postId)]?.value;

  PostEngagementEntry acquire(String postId, String uid) {
    if (_uid != uid) clear();
    _uid = uid;
    final key = (uid, postId);
    final entry =
        _entries.remove(key) ?? PostEngagementEntry._(this, postId, uid);
    _entries[key] = entry;
    entry._references++;
    _rebalance();
    return entry;
  }

  void release(PostEngagementEntry entry) {
    if (entry._invalid || entry._references == 0) return;
    entry._references--;
    _rebalance();
    final detached = _entries.entries
        .where((item) => item.value._references == 0)
        .toList();
    final excess = detached.length - maxCachedPosts;
    if (excess <= 0) return;
    for (final item in detached.take(excess)) {
      _entries.remove(item.key);
      item.value._invalidate();
    }
  }

  void _rebalance() {
    final active = _entries.values
        .toList()
        .reversed
        .where((entry) => entry._references > 0)
        .take(maxLivePosts)
        .toSet();
    for (final entry in _entries.values) {
      if (!active.contains(entry)) entry._stop();
    }
    for (final entry in active) {
      entry._start();
    }
  }

  void clear() {
    for (final entry in _entries.values) {
      entry._invalidate();
    }
    _entries.clear();
    _uid = null;
  }

  void dispose() => clear();
}

class PostEngagementEntry extends ChangeNotifier {
  PostEngagementEntry._(this._controller, this.postId, this.uid);

  final PostEngagementController _controller;
  final String postId, uid;
  PostEngagementDataSource get _source => _controller.source;
  int _references = 0;
  int _epoch = 0;
  bool _invalid = false;
  bool _live = false;
  bool _legacyLoading = false;
  DateTime? _legacyFetchedAt;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  final _errors = <String>{};

  EngagementTotals? _totals;
  bool? _liked, _saved, _wantedLike, _wantedSave;
  int? _optimisticLikes;
  bool? _optimisticLiked;
  var _liking = false, _saving = false;

  PostEngagementState get value {
    final likes = _liking ? _optimisticLikes : _totals?.likes;
    final baseLiked = _liking ? _optimisticLiked : _liked;
    final selected = _wantedLike ?? baseLiked;
    final adjustment =
        baseLiked == null || selected == null || baseLiked == selected
        ? 0
        : (selected ? 1 : -1);
    return (
      likes: likes == null ? null : (likes + adjustment).clamp(0, likes + 1),
      comments: _totals?.comments,
      liked: selected,
      saved: _wantedSave ?? _saved,
      failed: _errors.isNotEmpty,
      pendingLike: _liking,
      pendingSave: _saving,
    );
  }

  bool _isCurrent(int epoch) => !_invalid && _epoch == epoch;

  void _start() {
    if (_live || _invalid) return;
    _live = true;
    final epoch = ++_epoch;
    void listen<T>(String channel, Stream<T> stream, ValueChanged<T> apply) {
      _subscriptions.add(
        stream.listen(
          (data) {
            if (!_isCurrent(epoch)) return;
            final previous = value;
            _errors.remove(channel);
            apply(data);
            if (value != previous) notifyListeners();
          },
          onError: (Object _) {
            if (!_isCurrent(epoch)) return;
            if (_errors.add(channel)) notifyListeners();
          },
        ),
      );
    }

    listen('totals', _source.watchTotals(postId), (value) {
      if (value == null) {
        unawaited(_loadLegacy(epoch));
      } else {
        _applyTotals(value);
      }
    });
    listen('liked', _source.watchLike(postId, uid), (value) => _liked = value);
    listen('saved', _source.watchSave(postId, uid), (value) => _saved = value);
  }

  void _applyTotals(EngagementTotals totals) {
    if (_totals == null || totals.revision >= _totals!.revision) {
      _totals = totals;
    }
    if (totals.revision >= 0) _errors.remove('legacy');
  }

  Future<void> _loadLegacy(int epoch) async {
    if (_legacyLoading || (_totals?.revision ?? -1) >= 0) return;
    final fetchedAt = _legacyFetchedAt;
    if (fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(minutes: 1)) {
      return;
    }
    _legacyLoading = true;
    try {
      final result = await _source.legacyTotals(postId);
      if (!_isCurrent(epoch)) return;
      _errors.remove('legacy');
      _legacyFetchedAt = DateTime.now();
      _applyTotals(result);
    } catch (_) {
      if (_isCurrent(epoch) && (_totals?.revision ?? -1) < 0) {
        _errors.add('legacy');
      }
    } finally {
      if (_isCurrent(epoch)) {
        _legacyLoading = false;
        notifyListeners();
      }
    }
  }

  void _stop() {
    if (!_live) return;
    _live = false;
    _epoch++;
    _legacyLoading = false;
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
  }

  void _invalidate() {
    _stop();
    _invalid = true;
    _totals = null;
    _liked = _saved = _wantedLike = _wantedSave = _optimisticLiked = null;
    _optimisticLikes = null;
    _liking = _saving = false;
    _errors.clear();
    notifyListeners();
    dispose();
  }

  void retry() {
    if (_invalid) return;
    _errors.clear();
    _legacyFetchedAt = null;
    if (_live) {
      _stop();
      _start();
    }
    notifyListeners();
  }

  Future<void> toggleLike() async {
    final selected = value.liked;
    if (_invalid || selected == null) return;
    _wantedLike = !selected;
    _errors.remove('likeWrite');
    if (_liking) {
      notifyListeners();
      return;
    }
    _liking = true;
    _optimisticLikes = _totals?.likes;
    _optimisticLiked = _liked;
    notifyListeners();
    try {
      while (!_invalid &&
          _wantedLike != null &&
          _wantedLike != _optimisticLiked) {
        final target = _wantedLike!;
        final totals = await _source.setLike(postId, uid, target);
        if (_invalid) return;
        _applyTotals(totals);
        _optimisticLikes = _totals?.likes;
        _liked = _optimisticLiked = target;
        if (_wantedLike == target) _wantedLike = null;
        notifyListeners();
      }
    } catch (_) {
      if (!_invalid) _errors.add('likeWrite');
    } finally {
      if (!_invalid) {
        _wantedLike = null;
        _liking = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleSave() async {
    final selected = value.saved;
    if (_invalid || selected == null) return;
    _wantedSave = !selected;
    _errors.remove('saveWrite');
    if (_saving) {
      notifyListeners();
      return;
    }
    _saving = true;
    notifyListeners();
    try {
      while (!_invalid && _wantedSave != null && _wantedSave != _saved) {
        final target = _wantedSave!;
        await _source.setSave(postId, uid, target);
        if (_invalid) return;
        _saved = target;
        if (_wantedSave == target) _wantedSave = null;
        notifyListeners();
      }
    } catch (_) {
      if (!_invalid) _errors.add('saveWrite');
    } finally {
      if (!_invalid) {
        _wantedSave = null;
        _saving = false;
        notifyListeners();
      }
    }
  }
}

// Short-lived, bounded aggregate cache shared by recent and top mentions.
// Counts come from Firestore, never from the currently loaded feed subset.
final _counts =
    <String, ({DateTime at, Future<({int likes, int comments})> value})>{};
Future<({int likes, int comments})> postEngagement(String id) {
  final cached = _counts[id];
  if (cached != null &&
      DateTime.now().difference(cached.at) < const Duration(minutes: 1)) {
    return cached.value;
  }
  if (_counts.length >= 200) _counts.remove(_counts.keys.first);
  final db = FirebaseFirestore.instance;
  final future = () async {
    try {
      final snapshot = await _summary(db, id).get();
      final totals = _decodeTotals(snapshot.data());
      if (totals != null) {
        return (likes: totals.likes, comments: totals.comments);
      }
    } on FirebaseException catch (error) {
      // The aggregate still uses the caller's normal Firestore permissions.
      if (error.code != 'permission-denied') rethrow;
    }
    final totals = await _legacyTotals(db, id, LocalMediaClient.shared);
    return (likes: totals.likes, comments: totals.comments);
  }();
  _counts[id] = (at: DateTime.now(), value: future);
  return future;
}

Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> rankMentions(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> rows,
) async {
  final scores = <String, int>{};
  // At most four posts in flight, including on large restaurant accounts.
  for (var start = 0; start < rows.length; start += 4) {
    await Future.wait(
      rows.skip(start).take(4).map((row) async {
        final value = await postEngagement(row.id);
        scores[row.id] = value.likes + value.comments;
      }),
    );
  }
  return [...rows]
    ..sort((a, b) => (scores[b.id] ?? 0).compareTo(scores[a.id] ?? 0));
}

class PostEngagementLine extends StatefulWidget {
  const PostEngagementLine({super.key, required this.id});
  final String id;
  @override
  State<PostEngagementLine> createState() => _PostEngagementLineState();
}

class _PostEngagementLineState extends State<PostEngagementLine> {
  late Future<({int likes, int comments})> request = postEngagement(widget.id);
  @override
  void didUpdateWidget(covariant PostEngagementLine old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) request = postEngagement(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<({int likes, int comments})>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Text(l.bizLoadError);
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 12,
            width: 40,
            child: InlineLoading(compact: true),
          );
        }
        final count = snapshot.data!;
        return Text(
          '${count.likes} ${l.bizLikes} · ${count.comments} ${l.bizComments}',
        );
      },
    );
  }
}
