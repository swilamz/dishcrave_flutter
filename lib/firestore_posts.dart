import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';
import 'social_models.dart';

class FirestorePosts {
  FirestorePosts({FirebaseFirestore? firestore, LocalMediaClient? media})
    : db = firestore ?? FirebaseFirestore.instance,
      media = media ?? LocalMediaClient.shared;
  final FirebaseFirestore db;
  final LocalMediaClient media;
  final _uploads = <String, Map<String, String>>{};
  FoodPost decode(String id, Map<String, dynamic> j) => FoodPost(
    id: id,
    revision: j['revision'] ?? 0,
    createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
    author: j['authorUid'],
    authorName: j['authorName'] ?? '',
    authorHandle: j['authorHandle'] ?? '',
    caption: j['caption'],
    category: j['category'],
    location: j['location'] ?? '',
    restaurantId: j['restaurantId'],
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
  Stream<List<FoodPost>> watch() => db
      .collection('posts')
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map(
        (snapshot) => snapshot.docs.map((doc) {
          final j = doc.data();
          return FoodPost(
            id: doc.id,
            revision: (j['revision'] as num?)?.toInt() ?? 0,
            createdAt: (j['createdAt'] as Timestamp?)?.toDate(),
            author: j['authorUid'],
            authorName: j['authorName'] ?? 'Food lover',
            authorHandle: j['authorHandle'] ?? '',
            caption: j['caption'],
            category: j['category'],
            location: j['location'] ?? '',
            restaurantId: j['restaurantId'],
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
        }).toList(),
      );
  Future<void> refresh() async {
    await db
        .collection('posts')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .get(const GetOptions(source: Source.server));
  }

  Future<void> publish(FoodPost post, void Function(double) progress) async {
    final uid = media.userId;
    if (uid == null) throw const MediaFailure('Sign in before publishing.');
    await media.health();
    final uploaded = _uploads.putIfAbsent('$uid/${post.id}', () => {});
    final ids = <String>[];
    for (var i = 0; i < post.attachments.length; i++) {
      final item = post.attachments[i];
      final key = '$i:${item.path}';
      if (!uploaded.containsKey(key)) {
        final result = await media.upload(
          item.path,
          post.id,
          i,
          onProgress: (value) =>
              progress((i + value) / (post.attachments.length + 1)),
        );
        uploaded[key] = result['mediaId'] as String;
      }
      ids.add(uploaded[key]!);
    }
    await media.publish(post.id, {
      'caption': post.caption,
      'category': post.category,
      'location': post.location,
      'restaurantId': post.restaurantId,
      'businessRestaurantId': post.businessRestaurantId,
      'businessMenuItemId': post.businessMenuItemId,
      'mediaIds': ids,
    });
    progress(1);
    _uploads.remove('$uid/${post.id}');
  }

  Stream<List<Map<String, dynamic>>> interactions() => db
      .collection('postInteractions')
      .orderBy('createdAt', descending: true)
      .limit(500)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());
  Stream<Set<String>> saves(String uid) => db
      .collection('users')
      .doc(uid)
      .collection('savedPosts')
      .snapshots()
      .map((s) => s.docs.map((d) => d.id).toSet());
  Future<void> like(String postId, bool selected) async {
    final uid = media.userId;
    if (uid == null) throw const MediaFailure('Please sign in.');
    final ref = db.collection('postInteractions').doc('${uid}_${postId}_like');
    if (selected) {
      await ref.set({
        'uid': uid,
        'postId': postId,
        'kind': 'like',
        'text': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }

  Future<void> save(String postId, bool selected) async {
    final uid = media.userId;
    if (uid == null) throw const MediaFailure('Please sign in.');
    final ref = db
        .collection('users')
        .doc(uid)
        .collection('savedPosts')
        .doc(postId);
    if (selected) {
      await ref.set({'createdAt': FieldValue.serverTimestamp()});
    } else {
      await ref.delete();
    }
  }

  Future<void> comment(String postId, String text) async {
    final uid = media.userId;
    if (uid == null) throw const MediaFailure('Please sign in.');
    await db.collection('postInteractions').add({
      'uid': uid,
      'postId': postId,
      'kind': 'comment',
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  void clear() => _uploads.clear();
}
