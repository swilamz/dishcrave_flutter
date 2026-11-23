import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';

class CloudSocial {
  CloudSocial(this.db, this.media);
  final FirebaseFirestore db;
  final LocalMediaClient media;
  Stream<({Set<String> ids, bool cached})> following(
    String uid, {
    bool restaurants = false,
  }) => db
      .collection('users')
      .doc(uid)
      .collection(restaurants ? 'followingRestaurants' : 'following')
      .snapshots(includeMetadataChanges: true)
      .map(
        (s) => (
          ids: s.docs.map((d) => d.id).toSet(),
          cached: s.metadata.isFromCache,
        ),
      );
  Stream<int> followerCount(String uid) => db
      .collection('publicProfiles')
      .doc(uid)
      .snapshots()
      .map((d) => (d.data()?['followerCount'] as num?)?.toInt() ?? 0);
  Stream<List<Map<String, dynamic>>> notifications(String uid, int limit) => db
      .collection('users')
      .doc(uid)
      .collection('notifications')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map((d) => {...d.data(), 'id': d.id}).toList());
  Future<void> follow(
    String type,
    String id,
    bool selected, {
    String? expectedUid,
    String? actorRestaurantId,
  }) async {
    await media.socialRequest(
      '/v1/social/follow/$type/${Uri.encodeComponent(id)}',
      {'selected': selected, 'actorRestaurantId': ?actorRestaurantId},
      method: 'PUT',
      expectedUid: expectedUid,
    );
  }

  Stream<int> unread(String uid) => db
      .collection('users')
      .doc(uid)
      .collection('socialCounters')
      .doc('notifications')
      .snapshots()
      .map(
        (doc) =>
            ((doc.data()?['unread'] as num?)?.toInt() ?? 0).clamp(0, 1 << 30),
      );
  Future<void> readAll(String uid) async {
    while (true) {
      final response = await media.socialRequest(
        '/v1/social/notifications/read',
        {'all': true},
        expectedUid: uid,
      );
      if (response['done'] == true) return;
    }
  }

  Future<void> read(String uid, Iterable<String> ids) async {
    final selected = ids.take(100).toList();
    if (selected.isEmpty) return;
    await media.socialRequest('/v1/social/notifications/read', {
      'ids': selected,
    }, expectedUid: uid);
  }
}
