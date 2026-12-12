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

typedef FilteredPostRow = ({FeedCursor cursor, FoodPost? post});

/// Walk a stable cursor in bounded batches, advancing past filtered rows
/// even when the entire batch contains no visible posts.
Future<PostGridPage> readFilteredPostPage({
  required Future<List<FilteredPostRow>> Function(FeedCursor?, int) read,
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
      final post = row.post;
      if (post != null && posts.length == pageSize) {
        hasMore = true;
        break;
      }
      first ??= row.cursor;
      last = row.cursor;
      if (post != null) posts.add(post);
    }
    // The next visible row was found before the end of the fetched batch.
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
    caption: j['caption'] as String? ?? '',
    category: j['category'] as String? ?? '',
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

  Future<PostGridPage> _filteredPage(
    Query<Map<String, dynamic>> query, {
    required bool Function(Map<String, dynamic>) include,
    required FeedDirection direction,
    FeedCursor? boundary,
    int pageSize = 24,
    int batchSize = 32,
  }) {
    final older = direction == FeedDirection.older;
    final ordered = query
        .orderBy('createdAt', descending: older)
        .orderBy(FieldPath.documentId, descending: older);
    return readFilteredPostPage(
      direction: direction,
      boundary: boundary,
      pageSize: pageSize,
      batchSize: batchSize,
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
              post: include(row.data()) ? decode(row.id, row.data()) : null,
            ),
        ];
      },
    );
  }

  Future<PostGridPage> restaurantStoryPage(
    String restaurantId, {
    required bool authored,
    required FeedDirection direction,
    FeedCursor? boundary,
  }) => _filteredPage(
    db
        .collection('posts')
        .where(
          authored ? 'authorRestaurantId' : 'businessRestaurantId',
          isEqualTo: restaurantId,
        ),
    include: (row) => _isRestaurantStory(row, restaurantId, authored),
    direction: direction,
    boundary: boundary,
    pageSize: 6,
    batchSize: 12,
  );

  Stream<List<FoodPost>> watchRestaurantStories(
    String restaurantId,
    List<String> ids, {
    required bool authored,
  }) => db
      .collection('posts')
      .where(FieldPath.documentId, whereIn: ids)
      .snapshots(includeMetadataChanges: true)
      .where((snapshot) => !snapshot.metadata.isFromCache)
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            if (_isRestaurantStory(doc.data(), restaurantId, authored))
              decode(doc.id, doc.data()),
        ],
      );

  bool _isRestaurantStory(
    Map<String, dynamic> row,
    String restaurantId,
    bool authored,
  ) {
    final media = row['media'];
    final authorRestaurant = row['authorRestaurantId'];
    return (authored
            ? authorRestaurant == restaurantId
            : authorRestaurant == null &&
                  row['businessRestaurantId'] == restaurantId) &&
        media is List &&
        media.isNotEmpty &&
        media.every((item) => item is Map && item['mediaId'] is String);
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
      // Early personal posts can omit authorRestaurantId.
      return _filteredPage(
        db.collection('posts').where('authorUid', isEqualTo: uid),
        include: (row) => row['authorRestaurantId'] == null,
        direction: direction,
        boundary: boundary,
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
