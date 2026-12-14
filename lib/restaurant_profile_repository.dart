import 'customer_rating.dart';
export 'customer_rating.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'feed_timeline.dart';
import 'firestore_posts.dart';
import 'local_media_client.dart';
import 'product_telemetry.dart';
import 'restaurant_coordinates.dart';
import 'restaurant_opening_schedule.dart';
import 'restaurant_review_details.dart';
import 'social_models.dart';

enum RestaurantProfileIntent { save, review }

/// Public restaurant metadata. Verification/membership remain server controlled.
class RestaurantProfileData {
  RestaurantProfileData(this.id, Map<String, dynamic> data)
    : values = Map.unmodifiable(data),
      _publicProjection = false;

  RestaurantProfileData._projection(this.id, Map<String, dynamic> data)
    : values = Map.unmodifiable(data),
      _publicProjection = true;

  /// Read only the server's customer-facing projection. Management metadata
  /// is available exclusively through the authenticated manager workflow.
  factory RestaurantProfileData.public(String id, Map<String, dynamic> data) {
    const fields = {
      'name',
      'nameAr',
      'brand',
      'branch',
      'city',
      'neighborhood',
      'neighbourhood',
      'district',
      'address',
      'addressAr',
      'location',
      'category',
      'categories',
      'cuisine',
      'description',
      'hours',
      'publicEmail',
      'publicPhone',
      'logoId',
      'coverId',
      'photoIds',
      'menuIds',
      'menuItems',
      'menuCoverage',
      'menuScope',
      'menuSourceUrl',
      'menuVerifiedAt',
      'menuUpdatedAt',
      'verificationStatus',
      'claimable',
      'followerCount',
      'customerRating',
      'itemReviewCount',
      'itemRatingAverage',
      'restaurantAvailability',
      'availabilityEvidence',
      'hoursEvidence',
      'openingSchedule',
      'diningEvidence',
      'dietaryEvidence',
      'research',
      'latitude',
      'longitude',
      'locationEvidenceVerified',
      'locationEvidence',
      'googlePlaceId',
      'placeIdEvidenceVerified',
      'placeIdEvidence',
    };
    return RestaurantProfileData._projection(id, {
      for (final entry in data.entries)
        if (fields.contains(entry.key)) entry.key: entry.value,
    });
  }
  final String id;
  final Map<String, dynamic> values;
  final bool _publicProjection;
  String text(String key) =>
      values[key] is String ? (values[key] as String).trim() : '';
  late final customerRating = RestaurantReviewSummary.parse(
    values['customerRating'],
  );
  String get name => text('name');
  String get arabicName => text('nameAr');
  String get brand => text('brand');
  String get branch => text('branch');
  String get city => text('city');
  String get neighborhood =>
      [
        text('neighborhood'),
        text('neighbourhood'),
        text('district'),
      ].where((value) => value.isNotEmpty).firstOrNull ??
      '';
  String get cuisine => text('cuisine');
  List<String> get categories => values['categories'] is List
      ? (values['categories'] as List).whereType<String>().toList(
          growable: false,
        )
      : const [];
  String get menuCoverage => text('menuCoverage');
  String get menuScope => text('menuScope');
  String get verifiedAvailability {
    final value = text('restaurantAvailability');
    return _confirmedEvidence('availabilityEvidence', 'availability', value)
        ? value
        : '';
  }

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
  DateTime? get menuUpdatedAt => _checkedDate(values['menuUpdatedAt']);

  /// Mixed directory menus can have a different source for each item.
  RestaurantProfileData menuProvenanceFor(String itemId) {
    final items = values['menuItems'];
    if (items is List) {
      for (final item in items.whereType<Map>()) {
        if (item['id'] == itemId && item.containsKey('menuSourceUrl')) {
          return RestaurantProfileData.public(id, {
            'menuSourceUrl': item['menuSourceUrl'],
            'menuVerifiedAt': item['menuVerifiedAt'],
            'menuScope': item['menuScope'] ?? menuScope,
            'menuUpdatedAt': values['menuUpdatedAt'],
          });
        }
      }
    }
    return this;
  }

  Uri? get menuSource {
    final lastUpdate = _dateValue(values['menuUpdatedAt']);
    final checked = _checkedDate(values['menuVerifiedAt']);
    if (lastUpdate != null && _isFutureDay(lastUpdate)) return null;
    if (lastUpdate != null &&
        (checked == null || lastUpdate.isAfter(checked))) {
      return null;
    }
    return _sourceUri(values['menuSourceUrl']);
  }

  DateTime? get menuCheckedAt =>
      menuSource == null ? null : _checkedDate(values['menuVerifiedAt']);
  DateTime? get listingCheckedAt {
    final research = values['research'];
    if (research is! Map || research['sources'] is! List) return null;
    final sources = research['sources'] as List;
    return sources.any(
          (source) => source is Map && _sourceUri(source['url']) != null,
        )
        ? _checkedDate(research['researchedAt'])
        : null;
  }

  bool get locationConfirmed {
    final evidence = values['locationEvidence'];
    final position = coordinates;
    return placeIdConfirmed ||
        (position != null &&
            evidence is Map &&
            evidence['latitude'] == position.latitude &&
            evidence['longitude'] == position.longitude &&
            _confirmedLocationEvidence(evidence));
  }

  bool get placeIdConfirmed {
    final placeId = text('googlePlaceId');
    final evidence = values['placeIdEvidence'];
    if (placeId.isEmpty ||
        RegExp(r'\s').hasMatch(placeId) ||
        location.isEmpty ||
        evidence is! Map) {
      return false;
    }
    final serverReviewed = values['placeIdEvidenceVerified'] == true;
    final checkedAt = evidence['checkedAt'];
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    return evidence['precision'] == 'branch' &&
        evidence['address'] == location &&
        evidence['placeId'] == placeId &&
        _sourceUri(evidence['sourceUrl']) != null &&
        const {
          'official_locator',
          'owner_details',
          'licensed_map',
          'field_check',
        }.contains(evidence['sourceType']) &&
        const {'high', 'medium'}.contains(evidence['confidence']) &&
        (serverReviewed ||
            (!_publicProjection &&
                evidence['method'] is String &&
                (evidence['method'] as String).trim().length >= 4 &&
                (evidence['method'] as String).length <= 200 &&
                evidence['reviewer'] is String &&
                (evidence['reviewer'] as String).trim().length >= 2 &&
                (evidence['reviewer'] as String).length <= 120)) &&
        checkedAt is String &&
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(checkedAt) &&
        _checkedDate(checkedAt) != null &&
        checkedAt.compareTo(today) <= 0;
  }

  bool get hoursConfirmed =>
      _confirmedEvidence('hoursEvidence', 'hours', hours);

  late final RestaurantOpeningSchedule? openingSchedule =
      _confirmedEvidence('openingSchedule', 'address', location)
      ? RestaurantOpeningSchedule.parse(values['openingSchedule'])
      : null;

  Set<String> verifiedOptions(String key) {
    final evidence = values[key];
    if (!_confirmedEvidence(key, 'address', location) ||
        evidence is! Map ||
        evidence['options'] is! List) {
      return const {};
    }
    return (evidence['options'] as List).whereType<String>().toSet();
  }

  bool _confirmedEvidence(String key, String field, String sourceValue) {
    final evidence = values[key];
    return sourceValue.isNotEmpty &&
        evidence is Map &&
        evidence[field] == sourceValue &&
        _sourceUri(evidence['sourceUrl']) != null &&
        _checkedDate(evidence['checkedAt']) != null;
  }

  bool _confirmedLocationEvidence(Map evidence) {
    final checkedAt = evidence['checkedAt'];
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final serverReviewed = values['locationEvidenceVerified'] == true;
    return _confirmedEvidence('locationEvidence', 'address', location) &&
        const {
          'official_locator',
          'owner_details',
          'licensed_map',
          'field_check',
        }.contains(evidence['sourceType']) &&
        const {'high', 'medium'}.contains(evidence['confidence']) &&
        (serverReviewed ||
            (!_publicProjection &&
                evidence['method'] is String &&
                (evidence['method'] as String).trim().length >= 4 &&
                (evidence['method'] as String).length <= 200 &&
                evidence['reviewer'] is String &&
                (evidence['reviewer'] as String).trim().length >= 2 &&
                (evidence['reviewer'] as String).length <= 120)) &&
        checkedAt is String &&
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(checkedAt) &&
        checkedAt.compareTo(today) <= 0;
  }

  static Uri? _sourceUri(Object? value) {
    final uri = value is String ? Uri.tryParse(value.trim()) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri.replace(query: '', fragment: '');
  }

  static DateTime? _checkedDate(Object? value) {
    final date = _dateValue(value);
    return date == null || _isFutureDay(date) ? null : date;
  }

  static DateTime? _dateValue(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final date = DateTime.tryParse(value);
    if (date == null || date.toIso8601String().substring(0, 10) != value) {
      return null;
    }
    return date;
  }

  static bool _isFutureDay(DateTime date) {
    final value = date.toUtc(), now = DateTime.now().toUtc();
    return DateTime.utc(
      value.year,
      value.month,
      value.day,
    ).isAfter(DateTime.utc(now.year, now.month, now.day));
  }

  bool get claimable =>
      active &&
      const {'approved', 'unclaimed'}.contains(text('verificationStatus')) &&
      values['claimable'] == true;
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
      (!_publicProjection ||
          const {
            'approved',
            'unclaimed',
          }.contains(text('verificationStatus'))) &&
      ![
        'pending',
        'draft',
        'rejected',
        'changes_requested',
      ].contains(text('verificationStatus'));

  RestaurantCoordinates? get coordinates {
    final evidence = values['locationEvidence'];
    if (evidence is! Map ||
        evidence['precision'] != 'branch' ||
        evidence['address'] != location ||
        evidence['latitude'] != values['latitude'] ||
        evidence['longitude'] != values['longitude'] ||
        !_confirmedLocationEvidence(evidence)) {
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
    final hasPlaceId = placeIdConfirmed && !RegExp(r'\s').hasMatch(placeId);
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
      aspectRatings = _aspectRatings(data['details']),
      recommended =
          data['details'] is Map && data['details']['recommended'] is bool
          ? data['details']['recommended'] as bool
          : null,
      createdAt = data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : data['createdAt'] as DateTime?;
  final String id, uid, name, text;
  final String? authorRestaurantId;
  final double? rating;
  final Map<String, int> aspectRatings;
  final bool? recommended;
  final DateTime? createdAt;

  static Map<String, int> _aspectRatings(Object? value) => {
    if (value is Map)
      for (final field in restaurantReviewAspects)
        if (value[field] case final int score when score >= 1 && score <= 5)
          field: score,
  };
}

abstract class RestaurantProfileRepository {
  Stream<RestaurantProfileData?> restaurant(String id);
  Stream<bool> saved(String restaurantId, String uid);
  Stream<List<RestaurantFeedback>> feedback(String restaurantId, int limit);
  Stream<List<FoodPost>> mentions(String restaurantId, int limit);
  Stream<List<FoodPost>> authoredPosts(String restaurantId, int limit);
  Future<PostGridPage> storyPage(
    String restaurantId, {
    required bool authored,
    required FeedDirection direction,
    FeedCursor? boundary,
  });
  Stream<List<FoodPost>> watchStories(
    String restaurantId,
    List<String> ids, {
    required bool authored,
  });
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
  late final _storyPosts = FirestorePosts(firestore: db, media: media);
  @override
  Stream<RestaurantProfileData?> restaurant(String id) => db
      .doc('publicRestaurants/$id')
      .snapshots()
      .map(
        (row) => row.exists
            ? RestaurantProfileData.public(row.id, row.data()!)
            : null,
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

  Future<RestaurantReviewSummary?> reviewSummary(
    String id, {
    String? itemId,
  }) async {
    final uid = media.userId;
    final session = media.mediaSessionVersion;
    void checkSession() {
      if (media.userId != uid || media.mediaSessionVersion != session) {
        throw const MediaFailure('Account changed.');
      }
    }

    if (uid != null) {
      try {
        final result = await media.detailedReviewSummary(
          id,
          itemId: itemId,
          expectedUid: uid,
        );
        checkSession();
        return result;
      } on MediaFailure catch (error) {
        if (error.code == 'review_summary_unavailable') rethrow;
      } on Exception {
        // Older development backends may lack the summary endpoint or indexes.
      }
    }
    checkSession();
    final collection = db.collection(
      'restaurants/$id/${itemId == null ? 'reviews' : 'menuItemReviews'}',
    );
    final query = itemId == null
        ? collection
        : collection.where('itemId', isEqualTo: itemId);
    // A bounded compatibility read can only publish a complete server result.
    final snapshot = await query
        .limit(101)
        .get(const GetOptions(source: Source.server));
    checkSession();
    if (snapshot.docs.length > 100) return null;
    var count = 0;
    var total = 0.0;
    final buckets = List.filled(5, 0);
    for (final row in snapshot.docs) {
      final data = row.data();
      final rating = data['rating'];
      if (data['authorRestaurantId'] == null &&
          rating is num &&
          rating >= 1 &&
          rating <= 5 &&
          rating == rating.toInt()) {
        buckets[rating.toInt() - 1]++;
        count++;
        total += rating;
      }
    }
    return RestaurantReviewSummary.parse({
      'count': count,
      'average': count == 0 ? null : total / count,
      if (itemId == null) 'distribution': buckets,
    });
  }

  @override
  Stream<List<FoodPost>> mentions(String restaurantId, int limit) =>
      _posts('businessRestaurantId', restaurantId, limit);
  @override
  Stream<List<FoodPost>> authoredPosts(String restaurantId, int limit) =>
      _posts('authorRestaurantId', restaurantId, limit);

  @override
  Future<PostGridPage> storyPage(
    String restaurantId, {
    required bool authored,
    required FeedDirection direction,
    FeedCursor? boundary,
  }) => _storyPosts.restaurantStoryPage(
    restaurantId,
    authored: authored,
    direction: direction,
    boundary: boundary,
  );

  @override
  Stream<List<FoodPost>> watchStories(
    String restaurantId,
    List<String> ids, {
    required bool authored,
  }) =>
      _storyPosts.watchRestaurantStories(restaurantId, ids, authored: authored);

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
    ProductTelemetry.instance.log(
      selected ? ProductEvent.restaurantSaved : ProductEvent.restaurantUnsaved,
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
