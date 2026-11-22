import 'package:cloud_firestore/cloud_firestore.dart';

import 'post_engagement.dart';
import 'restaurant_profile_repository.dart';
import 'social_models.dart';

class BusinessMetricSeries {
  const BusinessMetricSeries({
    required this.current,
    required this.previous,
    this.daily = const [],
  });
  final int current, previous;
  final List<int> daily;
  int get direction => current.compareTo(previous);
  double? get changeRatio =>
      previous == 0 ? null : (current - previous) / previous;
}

class BusinessPostCount {
  const BusinessPostCount(this.current, this.previous);
  final int current, previous;
  BusinessMetricSeries get trend =>
      BusinessMetricSeries(current: current, previous: previous);
}

class BusinessMetrics {
  const BusinessMetrics({
    this.views = 0,
    this.saves = 0,
    this.directions = 0,
    this.previousViews = 0,
    this.previousSaves = 0,
    this.previousDirections = 0,
    this.daily = const {},
  });
  final int views,
      saves,
      directions,
      previousViews,
      previousSaves,
      previousDirections;
  final Map<String, List<int>> daily;
  BusinessMetricSeries series(String key) => BusinessMetricSeries(
    current: switch (key) {
      'views' => views,
      'saves' => saves,
      _ => directions,
    },
    previous: switch (key) {
      'views' => previousViews,
      'saves' => previousSaves,
      _ => previousDirections,
    },
    daily: daily[key] ?? const [],
  );

  factory BusinessMetrics.fromDays(
    Iterable<Map<String, dynamic>> records,
    DateTime since,
    int days,
  ) {
    final current = {
      for (final key in ['views', 'saves', 'directions'])
        key: List<int>.filled(days, 0),
    };
    final previous = {for (final key in current.keys) key: 0};
    for (final record in records) {
      final day = record['day'];
      if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
        continue;
      }
      final date = DateTime.tryParse('${day}T00:00:00Z');
      if (date == null) continue;
      final index = date.difference(since).inDays;
      if (index < -days || index >= days) continue;
      for (final key in current.keys) {
        final raw = record[key],
            value = raw is num ? raw.toInt().clamp(0, 1 << 53) : 0;
        if (index >= 0) {
          current[key]![index] += value;
        } else {
          previous[key] = previous[key]! + value;
        }
      }
    }
    int total(String key) =>
        current[key]!.fold(0, (running, value) => running + value);
    return BusinessMetrics(
      views: total('views'),
      saves: total('saves'),
      directions: total('directions'),
      previousViews: previous['views']!,
      previousSaves: previous['saves']!,
      previousDirections: previous['directions']!,
      daily: Map.unmodifiable(
        current.map(
          (key, value) => MapEntry(key, List<int>.unmodifiable(value)),
        ),
      ),
    );
  }
}

/// Daily events are UTC buckets. The selected range includes today and the
/// preceding N-1 calendar days for both metrics and tagged-post counts.
DateTime dashboardPeriodStart(DateTime now, int days) {
  final utc = now.toUtc();
  return DateTime.utc(
    utc.year,
    utc.month,
    utc.day,
  ).subtract(Duration(days: days - 1));
}

abstract class BusinessDashboardRepository {
  RestaurantProfileRepository get profiles;
  Stream<BusinessMetrics> metrics(
    String id,
    DateTime since, {
    required int days,
  });
  Future<BusinessPostCount> taggedCount(
    String id,
    DateTime since, {
    required int days,
  });
  Stream<String> reviewNote(String uid, {required String restaurantId});
  Future<List<FoodPost>> topPosts(List<FoodPost> posts);
}

class FirestoreBusinessDashboardRepository
    implements BusinessDashboardRepository {
  FirestoreBusinessDashboardRepository({
    FirebaseFirestore? db,
    RestaurantProfileRepository? profiles,
  }) : db = db ?? FirebaseFirestore.instance,
       profiles = profiles ?? FirestoreRestaurantProfileRepository(db: db);
  final FirebaseFirestore db;
  @override
  final RestaurantProfileRepository profiles;
  @override
  Stream<BusinessMetrics> metrics(
    String id,
    DateTime since, {
    required int days,
  }) => db
      .collection('restaurants/$id/dailyMetrics')
      .where(
        'day',
        isGreaterThanOrEqualTo: since
            .subtract(Duration(days: days))
            .toIso8601String()
            .substring(0, 10),
      )
      .where(
        'day',
        isLessThan: since
            .add(Duration(days: days))
            .toIso8601String()
            .substring(0, 10),
      )
      .limit(days * 2)
      .snapshots()
      .map(
        (snapshot) => BusinessMetrics.fromDays(
          snapshot.docs.map((row) => row.data()),
          since,
          days,
        ),
      );
  @override
  Future<BusinessPostCount> taggedCount(
    String id,
    DateTime since, {
    required int days,
  }) async {
    Future<int> count(DateTime from, DateTime to) async =>
        (await db
                .collection('posts')
                .where('businessRestaurantId', isEqualTo: id)
                .where(
                  'createdAt',
                  isGreaterThanOrEqualTo: Timestamp.fromDate(from),
                )
                .where('createdAt', isLessThan: Timestamp.fromDate(to))
                .count()
                .get())
            .count ??
        0;
    final counts = await Future.wait([
      count(since, since.add(Duration(days: days))),
      count(since.subtract(Duration(days: days)), since),
    ]);
    return BusinessPostCount(counts[0], counts[1]);
  }

  @override
  Stream<String> reviewNote(String uid, {required String restaurantId}) =>
      db.doc('businessApplications/$uid').snapshots().map((row) {
        final application = row.data();
        if ((application?['claimRestaurantId'] ?? uid) != restaurantId) {
          return '';
        }
        return (application?['note'] as String? ?? '').trim();
      });
  @override
  Future<List<FoodPost>> topPosts(List<FoodPost> posts) async {
    final scores = <String, int>{};
    for (var start = 0; start < posts.length; start += 4) {
      await Future.wait(
        posts.skip(start).take(4).map((post) async {
          final count = await postEngagement(post.id);
          scores[post.id] = count.likes + count.comments;
        }),
      );
    }
    return [...posts]
      ..sort((a, b) => (scores[b.id] ?? 0).compareTo(scores[a.id] ?? 0));
  }
}
