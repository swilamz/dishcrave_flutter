import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';
import 'restaurant_coordinates.dart';
import 'social_models.dart';

/// Public restaurant metadata. Verification/membership remain server controlled.
class RestaurantProfileData {
  RestaurantProfileData(this.id, Map<String, dynamic> data)
    : values = Map.unmodifiable(data);
  final String id;
  final Map<String, dynamic> values;
  String text(String key) =>
      values[key] is String ? (values[key] as String).trim() : '';
  String get name => text('name');
  String get postTagName {
    if (text('branch').isEmpty) return name;
    final branchSeparator = name.lastIndexOf(' · ');
    return branchSeparator > 0 ? name.substring(0, branchSeparator) : name;
  }

  String get description => text('description');
  String get category => text('category');
  String get address => text('address');
  String get location => address.isNotEmpty ? address : text('location');
  String get storyLocation => location.isNotEmpty
      ? location
      : [
          text('branch'),
          text('city'),
        ].where((part) => part.isNotEmpty).join(', ');
  String get hours => text('hours');
  String get publicEmail => text('publicEmail');
  String get publicPhone => text('publicPhone');
  String get logo => text('logoId');
  String get cover => text('coverId');
  bool get verified => text('verificationStatus') == 'approved';
  bool get claimable =>
      active &&
      values['ownerUid'] == null &&
      values['managerUids'] is List &&
      (values['managerUids'] as List).isEmpty &&
      ((text('listingKind') == 'unclaimed' &&
              text('verificationStatus') == 'unclaimed') ||
          (verified && values['managementReviewRequired'] == true));
  int get followers =>
      (values['followerCount'] as num?)?.toInt().clamp(0, 1 << 53) ?? 0;
  List<String> media(String key) =>
      (values[key] is List ? values[key] as List : const [])
          .whereType<String>()
          .where((v) => v.trim().isNotEmpty)
          .toSet()
          .toList(growable: false);
  bool managedBy(String? uid) =>
      uid != null &&
      values['managerUids'] is List &&
      (values['managerUids'] as List).contains(uid);
  bool get active =>
      (values['suspended'] == null || values['suspended'] == false) &&
      (values['deleted'] == null || values['deleted'] == false) &&
      values['deletedAt'] == null &&
      !['suspended', 'deleted'].contains(text('verificationStatus')) &&
      !['suspended', 'deleted'].contains(text('status'));
  bool canManage(String? uid) => verified && active && managedBy(uid);
  bool get discoverable =>
      active &&
      ![
        'pending',
        'draft',
        'rejected',
        'changes_requested',
      ].contains(text('verificationStatus'));

  RestaurantCoordinates? get coordinates {
    final evidence = values['locationEvidence'];
    if (evidence != null &&
        (evidence is! Map || evidence['precision'] != 'branch')) {
      return null;
    }
    final region = '${text('city')} ${text('address')} ${text('location')}'
        .toLowerCase();
    return RestaurantCoordinates.parse(
      values['latitude'],
      values['longitude'],
      inAlexandria: [
        'alexandria',
        'الإسكندرية',
        'الاسكندرية',
      ].any(region.contains),
    );
  }

  /// Prefer a provider listing, then checked coordinates, then a full address.
  Uri? get directionsUri {
    final placeId = text('googlePlaceId');
    final hasPlaceId = placeId.isNotEmpty && !RegExp(r'\s').hasMatch(placeId);
    final position = coordinates;
    final namedAddress = [name, location].where((v) => v.isNotEmpty).join(', ');
    final coordinateText = position == null
        ? ''
        : '${position.latitude},${position.longitude}';
    final destination = hasPlaceId && namedAddress.isNotEmpty
        ? namedAddress
        : coordinateText.isNotEmpty
        ? coordinateText
        : location.isNotEmpty
        ? namedAddress
        : '';
    if (destination.isEmpty) return null;
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': destination,
      if (hasPlaceId) 'destination_place_id': placeId,
    });
  }
}

class RestaurantFeedback {
  RestaurantFeedback(this.id, Map<String, dynamic> data)
    : uid = data['uid'] as String? ?? id,
      authorRestaurantId = data['authorRestaurantId'] as String?,
      name = data['name'] as String? ?? '',
      text = data['text'] as String? ?? '',
      rating = data['rating'] is num
          ? (data['rating'] as num).toDouble()
          : null,
      createdAt = data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : data['createdAt'] as DateTime?;
  final String id, uid, name, text;
  final String? authorRestaurantId;
  final double? rating;
  final DateTime? createdAt;
}

abstract class RestaurantProfileRepository {
  Stream<RestaurantProfileData?> restaurant(String id);
  Stream<bool> saved(String restaurantId, String uid);
  Stream<List<RestaurantFeedback>> feedback(String restaurantId, int limit);
  Stream<List<FoodPost>> mentions(String restaurantId, int limit);
  Stream<List<FoodPost>> authoredPosts(String restaurantId, int limit);
  Future<void> save(String restaurantId, String uid, bool selected);
  Future<void> metric(String restaurantId, String uid, String kind);
}

class FirestoreRestaurantProfileRepository
    implements RestaurantProfileRepository {
  FirestoreRestaurantProfileRepository({
    FirebaseFirestore? db,
    LocalMediaClient? media,
  }) : db = db ?? FirebaseFirestore.instance,
       media = media ?? LocalMediaClient.shared;
  final FirebaseFirestore db;
  final LocalMediaClient media;
  @override
  Stream<RestaurantProfileData?> restaurant(String id) => db
      .doc('restaurants/$id')
      .snapshots()
      .map(
        (row) => row.exists ? RestaurantProfileData(row.id, row.data()!) : null,
      );
  @override
  Stream<bool> saved(String restaurantId, String uid) => db
      .doc('users/$uid/savedRestaurants/$restaurantId')
      .snapshots()
      .map((d) => d.exists);
  @override
  Stream<List<RestaurantFeedback>> feedback(String restaurantId, int limit) =>
      db
          .collection('restaurants/$restaurantId/reviews')
          .orderBy('createdAt', descending: true)
          .limit(limit.clamp(1, 100))
          .snapshots()
          .map(
            (s) =>
                s.docs.map((d) => RestaurantFeedback(d.id, d.data())).toList(),
          );
  @override
  Stream<List<FoodPost>> mentions(String restaurantId, int limit) =>
      _posts('businessRestaurantId', restaurantId, limit);
  @override
  Stream<List<FoodPost>> authoredPosts(String restaurantId, int limit) =>
      _posts('authorRestaurantId', restaurantId, limit);

  Stream<List<FoodPost>> _posts(String field, String restaurantId, int limit) =>
      db
          .collection('posts')
          .where(field, isEqualTo: restaurantId)
          .orderBy('createdAt', descending: true)
          .limit(limit.clamp(1, 100))
          .snapshots()
          .map(
            (s) => s.docs
                .where(
                  (d) =>
                      d.data()['media'] is List &&
                      (d.data()['media'] as List).isNotEmpty,
                )
                .map((d) {
                  final p = d.data();
                  return FoodPost(
                    id: d.id,
                    author: p['authorUid'] as String? ?? '',
                    authorRestaurantId: p['authorRestaurantId'] as String?,
                    authorName: p['authorName'] as String? ?? '',
                    authorHandle: p['authorHandle'] as String? ?? '',
                    revision: (p['revision'] as num?)?.toInt() ?? 0,
                    caption: p['caption'] as String? ?? '',
                    category: p['category'] as String? ?? '',
                    location: p['location'] as String? ?? '',
                    businessRestaurantId: p['businessRestaurantId'] as String?,
                    businessMenuItemId: p['businessMenuItemId'] as String?,
                    restaurantId: p['restaurantId'] as int?,
                    createdAt: (p['createdAt'] as Timestamp?)?.toDate(),
                    attachments: (p['media'] as List)
                        .map(
                          (m) => PostMedia(
                            'local-media:${m['mediaId']}',
                            video: m['mediaType'] == 'video',
                          ),
                        )
                        .toList(),
                  );
                })
                .toList(),
          );
  @override
  Future<void> save(String id, String uid, bool selected) async {
    await media.socialRequest(
      '/v1/business/restaurants/${Uri.encodeComponent(id)}/save',
      {'selected': selected},
      method: 'PUT',
      expectedUid: uid,
    );
  }

  @override
  Future<void> metric(String id, String uid, String kind) async {
    await media.socialRequest(
      '/v1/business/restaurants/${Uri.encodeComponent(id)}/metrics',
      {'kind': kind},
      expectedUid: uid,
    );
  }
}
