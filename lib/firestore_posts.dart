import 'package:cloud_firestore/cloud_firestore.dart';

import 'feed_timeline.dart';
import 'local_media_client.dart';
import 'social_models.dart';

typedef PostGridPage = ({
  List<FoodPost> posts,
  FeedCursor? first,
  FeedCursor? last,
  bool hasMore,
});

typedef ProfilePostRow = ({FeedCursor cursor, FoodPost? personalPost});

/// Legacy personal documents can omit authorRestaurantId. Walk the existing
/// author index in bounded batches until a visible page is filled. Advance past
/// scanned business rows even when a batch has no personal posts.
Future<PostGridPage> readPersonalProfilePage({
  required Future<List<ProfilePostRow>> Function(FeedCursor?, int) read,
  required FeedDirection direction,
  FeedCursor? boundary,
  int pageSize = 24,
  int batchSize = 32,
  int maxBatches = 6,
}) async {
  final posts = <FoodPost>[];
  FeedCursor? first, last;
  var hasMore = true;
  for (var batch = 0; batch < maxBatches && hasMore; batch++) {
    final rows = await read(last ?? boundary, batchSize);
    hasMore = rows.length == batchSize;
    for (final row in rows) {
      final post = row.personalPost;
      if (post != null && posts.length == pageSize) {
        hasMore = true;
        break;
      }
      first ??= row.cursor;
      last = row.cursor;
      if (post != null) posts.add(post);
    }
    // The next personal row was found before the end of the fetched batch.
    if (rows.isNotEmpty && last != rows.last.cursor) break;
  }
  if (posts.isEmpty && !hasMore) {
    return (posts: posts, first: null, last: null, hasMore: false);
  }
  return direction == FeedDirection.older
      ? (posts: posts, first: first, last: last, hasMore: hasMore)
      : (
          posts: posts.reversed.toList(),
          first: last,
          last: first,
          hasMore: hasMore,
        );
}

class FirestorePosts {
  FirestorePosts({FirebaseFirestore? firestore, LocalMediaClient? media})
    : db = firestore ?? FirebaseFirestore.instance,
      media = media ?? LocalMediaClient.shared;
  final FirebaseFirestore db;
  final LocalMediaClient media;
  final _uploads = <String, Map<String, String>>{};
  FoodPost decode(String id, Map<String, dynamic> j) => FoodPost(
    id: id,
    revision: (j['revision'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
    author: j['authorUid'] as String? ?? '',
    authorName: j['authorName'] ?? '',
    authorHandle: j['authorHandle'] ?? '',
    caption: j['caption'],
    category: j['category'],
    location: j['location'] ?? '',
    restaurantId: j['restaurantId'],
    authorRestaurantId: j['authorRestaurantId'] as String?,
    businessRestaurantId: j['businessRestaurantId'],
    businessMenuItemId: j['businessMenuItemId'],
    attachments: (j['media'] as List)
        .map(
          (m) => PostMedia(
            'local-media:${m['mediaId']}',
            video: m['mediaType'] == 'video',
          ),
        )
        .toList(),
  );
  FeedSource get homeFeed =>
      _FirestoreFeedSource(db.collection('posts'), decode);

  List<FeedSource> followingSources(
    Set<String> users,
    Set<String> restaurants,
  ) {
    final sources = <FeedSource>[];
    for (final entry in {
      'authorUid': users,
      'authorRestaurantId': restaurants,
      'businessRestaurantId': restaurants,
    }.entries) {
      final ids = entry.value.toList()..sort();
      for (var start = 0; start < ids.length; start += 30) {
        final query = db
            .collection('posts')
            .where(entry.key, whereIn: ids.skip(start).take(30).toList());
        sources.add(_FirestoreFeedSource(query, decode));
      }
    }
    return sources;
  }

  Stream<FoodPost?> watchPost(String id) => db
      .collection('posts')
      .doc(id)
      .snapshots(includeMetadataChanges: true)
      .where((snapshot) => !snapshot.metadata.isFromCache)
      .map((snapshot) => snapshot.exists ? decode(id, snapshot.data()!) : null);

  Future<FoodPost?> loadPost(String id) async {
    final document = await db
        .collection('posts')
        .doc(id)
        .get()
        .timeout(const Duration(seconds: 15));
    return document.exists ? decode(id, document.data()!) : null;
  }

  Future<int> personalPostCount(String uid) async {
    final authored = db.collection('posts').where('authorUid', isEqualTo: uid);
    final totals = await Future.wait([
      authored.count().get(),
      authored.where('authorRestaurantId', isGreaterThan: '').count().get(),
    ]).timeout(const Duration(seconds: 15));
    final all = totals.first.count, branded = totals.last.count;
    if (all == null || branded == null) {
      throw StateError('Post count is unavailable');
    }
    return all >= branded ? all - branded : 0;
  }

  Future<PostGridPage> profilePage(
    String uid, {
    required bool saved,
    FeedCursor? boundary,
    FeedDirection direction = FeedDirection.older,
  }) async {
    const size = 24;
    final older = direction == FeedDirection.older;
    if (!saved) {
      final ordered = db
          .collection('posts')
          .where('authorUid', isEqualTo: uid)
          .orderBy('createdAt', descending: older)
          .orderBy(FieldPath.documentId, descending: older);
      return readPersonalProfilePage(
        direction: direction,
        boundary: boundary,
        read: (after, limit) async {
          final query = after == null
              ? ordered
              : ordered.startAfter(_cursorValues(after));
          final page = await query
              .limit(limit)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 15));
          return [
            for (final row in page.docs)
              (
                cursor: _documentCursor(row),
                personalPost: row.data()['authorRestaurantId'] == null
                    ? decode(row.id, row.data())
                    : null,
              ),
          ];
        },
      );
    }
    final bookmarks = db.collection('users').doc(uid).collection('savedPosts');
    var ordered = bookmarks
        .orderBy('createdAt', descending: true)
        .orderBy(FieldPath.documentId, descending: true);
    if (boundary != null) {
      ordered = older
          ? ordered.startAfter(_cursorValues(boundary))
          : ordered.endBefore(_cursorValues(boundary));
    }
    final result =
        await (older ? ordered.limit(size + 1) : ordered.limitToLast(size + 1))
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 15));
    final rows = older
        ? result.docs.take(size).toList()
        : result.docs.skip(result.docs.length > size ? 1 : 0).toList();
    final posts = <FoodPost>[];
    if (rows.isNotEmpty) {
      // Read only post documents on this private bookmark page.
      final linked = await db
          .collection('posts')
          .where(
            FieldPath.documentId,
            whereIn: rows.map((doc) => doc.id).toList(),
          )
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      final byId = {for (final doc in linked.docs) doc.id: doc.data()};
      for (final save in rows) {
        if (byId[save.id] case final data?) posts.add(decode(save.id, data));
      }
    }
    return (
      posts: posts,
      first: rows.isEmpty ? null : _documentCursor(rows.first),
      last: rows.isEmpty ? null : _documentCursor(rows.last),
      hasMore: result.docs.length > size,
    );
  }

  Future<void> publish(
    FoodPost post,
    void Function(double) progress, {
    required String? expectedUid,
    void Function()? checkSession,
  }) async {
    final uid = expectedUid;
    if (uid == null || uid != media.userId) {
      throw const MediaFailure('Sign in again before publishing.');
    }
    await media.health();
    checkSession?.call();
    final uploaded = _uploads.putIfAbsent('$uid/${post.id}', () => {});
    final ids = <String>[];
    for (var i = 0; i < post.attachments.length; i++) {
      checkSession?.call();
      final item = post.attachments[i];
      final key = '$i:${item.path}';
      if (!uploaded.containsKey(key)) {
        final result = await media.upload(
          item.path,
          post.id,
          i,
          expectedUid: uid,
          checkSession: checkSession,
          onProgress: (value) =>
              progress((i + value) / (post.attachments.length + 1)),
        );
        uploaded[key] = result['mediaId'] as String;
      }
      ids.add(uploaded[key]!);
    }
    try {
      await media.publish(
        post.id,
        {
          'caption': post.caption,
          'category': post.category,
          'location': post.authorRestaurantId == null ? post.location : '',
          'restaurantId': post.restaurantId,
          'authorRestaurantId': post.authorRestaurantId,
          'businessRestaurantId': post.businessRestaurantId,
          'businessMenuItemId': post.businessMenuItemId,
          'mediaIds': ids,
        },
        expectedUid: uid,
        checkSession: checkSession,
      );
    } on MediaFailure catch (failure) {
      // Staged uploads can expire while a draft remains open. Forget only
      // this draft's cached IDs so the next retry reuploads its local files.
      // The server deduplicates any surviving uploads by post and slot.
      if (failure.code == 'story_media_unavailable') {
        _uploads.remove('$uid/${post.id}');
      }
      rethrow;
    }
    progress(1);
    _uploads.remove('$uid/${post.id}');
  }

  void clear() => _uploads.clear();
}

List<Object> _cursorValues(FeedCursor cursor) => [
  Timestamp(cursor.seconds, cursor.nanoseconds),
  cursor.id,
];

FeedCursor _documentCursor(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
  final timestamp = doc.get('createdAt') as Timestamp;
  return FeedCursor(timestamp.seconds, timestamp.nanoseconds, doc.id);
}

class _FirestoreFeedSource implements FeedSource {
  _FirestoreFeedSource(Query<Map<String, dynamic>> query, this.decode)
    : _ordered = query
          .orderBy('createdAt', descending: true)
          .orderBy(FieldPath.documentId, descending: true);

  final Query<Map<String, dynamic>> _ordered;
  final FoodPost Function(String, Map<String, dynamic>) decode;

  @override
  Future<List<FeedEntry>> fetch(
    FeedDirection direction,
    FeedCursor? boundary,
    int limit, {
    bool cached = false,
  }) async {
    final older = direction == FeedDirection.older;
    final scoped = boundary == null
        ? _ordered
        : older
        ? _ordered.startAfter(_cursorValues(boundary))
        : _ordered.endBefore(_cursorValues(boundary));
    final page = older ? scoped.limit(limit) : scoped.limitToLast(limit);
    final snapshot = await page
        .get(GetOptions(source: cached ? Source.cache : Source.server))
        .timeout(const Duration(seconds: 15));
    return (older ? snapshot.docs : snapshot.docs.reversed).map((doc) {
      return (cursor: _documentCursor(doc), post: decode(doc.id, doc.data()));
    }).toList();
  }

  @override
  Stream<bool> watchNewer(FeedCursor? head) {
    final query = head == null
        ? _ordered
        : _ordered.endBefore(_cursorValues(head));
    return query
        .limit(1)
        .snapshots(includeMetadataChanges: true)
        .where((snapshot) => !snapshot.metadata.isFromCache)
        .map((snapshot) => snapshot.docs.isNotEmpty)
        .distinct();
  }
}
