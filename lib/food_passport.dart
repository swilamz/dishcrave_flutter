import 'account_device_writes.dart' show writeAccountData;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';
import 'firestore_posts.dart';
import 'restaurant_profile_repository.dart';
import 'social_models.dart';

typedef Venue = RestaurantProfileData;

Venue demoVenue(Restaurant r) => Venue('demo-${r.id}', {
  'name': r.name,
  'cuisine': r.cuisine,
  'demoId': r.id,
});

// Some directory records only carry a street address. Prefer the explicit
// district and never treat an arbitrary street, mall or city as a neighborhood.
String passportDistrict(Venue venue) {
  if (venue.neighborhood.isNotEmpty) return venue.neighborhood;
  const known = [
    'Raml Station',
    'El Shatby',
    'San Stefano',
    'Moharram Beik',
    'El Max',
    'Sidi Beshr',
    'Gleem',
    'Kafr Abdo',
    'Zamalek',
    'Maadi',
    'New Cairo',
  ];
  final address = venue.location.toLowerCase();
  return known
          .where(
            (name) =>
                RegExp('\\b${RegExp.escape(name.toLowerCase())}\\b')
                    .hasMatch(address),
          )
          .firstOrNull ??
      '';
}

class PassportEntry {
  const PassportEntry(
    this.venue,
    this.date, {
    this.dish = '',
    this.rating,
    this.cents,
    this.area = '',
    this.cuisine = '',
  });
  final Venue venue;
  final DateTime? date;
  final String dish, area, cuisine;
  final int? rating, cents;
  String get district => area.isEmpty ? passportDistrict(venue) : area;
  String get food => cuisine.isEmpty
      ? venue.cuisine.split(RegExp(r'[/·،,]')).first.trim()
      : cuisine;
  DateTime? get month =>
      date == null ? null : DateTime(date!.year, date!.month);
  String get key => jsonEncode([
    venue.id,
    date?.year,
    date?.month,
    date?.day,
    dish.trim().toLowerCase(),
  ]);
  Map<String, dynamic> toJson() => {
    'id': venue.id,
    'venue': {
      for (final k in [
        'name',
        'nameAr',
        'branch',
        'address',
        'location',
        'city',
        'neighborhood',
        'neighbourhood',
        'district',
        'cuisine',
        'demoId',
        'coverId',
        'category',
      ])
        if (venue.values[k] != null) k: venue.values[k],
    },
    'date': date?.toIso8601String(),
    'dish': dish,
    'rating': rating,
    'cents': cents,
    'area': area,
    'cuisine': cuisine,
  };
  factory PassportEntry.decode(String raw) {
    final m = jsonDecode(raw);
    return PassportEntry(
      Venue(m['id'], m['venue']),
      DateTime.parse(m['date']),
      dish: m['dish'],
      rating: m['rating'],
      cents: m['cents'],
      area: m['area'],
      cuisine: m['cuisine'],
    );
  }
  PassportEntry merge(PassportEntry old) => PassportEntry(
    venue,
    date,
    dish: dish,
    rating: rating ?? old.rating,
    cents: cents ?? old.cents,
    area: area.isEmpty ? old.area : area,
    cuisine: cuisine.isEmpty ? old.cuisine : cuisine,
  );
}

class FoodPassport {
  FoodPassport(Iterable<PassportEntry> source) {
    final merged = <String, PassportEntry>{};
    for (final v in source) {
      merged.update(v.key, (old) => v.merge(old), ifAbsent: () => v);
    }
    entries = merged.values.toList()
      ..sort(
        (a, b) => (b.date?.millisecondsSinceEpoch ?? 0).compareTo(
          a.date?.millisecondsSinceEpoch ?? 0,
        ),
      );
    final days = <Object>{};
    final dishDays = {
      for (final v in entries)
        if (v.dish.isNotEmpty)
          (v.venue.id, v.date?.year, v.date?.month, v.date?.day),
    };
    for (final v in entries) {
      final id = v.venue.id,
          day = (id, v.date?.year, v.date?.month, v.date?.day);
      stamps.putIfAbsent(id, () => v);
      if (days.add(day)) frequency.update(id, (n) => n + 1, ifAbsent: () => 1);
      if (v.dish.isNotEmpty) dishes.add(v);
      if (v.district.isNotEmpty) {
        areas.putIfAbsent(v.district, () => {}).add(id);
      }
      if (v.food.isNotEmpty && (v.dish.isNotEmpty || !dishDays.contains(day))) {
        cuisines.update(v.food, (n) => n + 1, ifAbsent: () => 1);
      }
      if (v.cents != null) spent = (spent ?? 0) + v.cents!;
    }
  }
  late final List<PassportEntry> entries;
  final stamps = <String, PassportEntry>{}, dishes = <PassportEntry>[];
  final areas = <String, Set<String>>{},
      cuisines = <String, int>{},
      frequency = <String, int>{};
  int? spent;
  static List<String> ranked(Map<String, int> counts) =>
      counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  List<DateTime> get months =>
      entries.map((e) => e.month).whereType<DateTime>().toSet().toList();
  FoodPassport during(DateTime month) =>
      FoodPassport(entries.where((e) => e.month == month));
  int unlocked(DateTime month) => during(month).areas.keys
      .where(
        (a) => !entries.any(
          (e) => e.district == a && e.date?.isBefore(month) == true,
        ),
      )
      .length;
}

class PassportHistory {
  PassportHistory({
    this.venues = const {},
    this.reviews = const [],
    this.posts = const [],
  });
  final Map<String, Venue> venues;
  final List<Map<String, dynamic>> reviews;
  final List<FoodPost> posts;
  FoodPassport journal(String uid, List<PassportEntry> manual) {
    final rows = <PassportEntry>[];
    void add(
      String? id,
      String? item,
      DateTime? date, {
      int? rating,
      int? cents,
    }) {
      final r = venues[id];
      if (r == null || !r.discoverable) return;
      final menu = (r.values['menuItems'] as List? ?? []).whereType<Map>();
      final name = item == null
          ? ''
          : menu
                    .where(
                      (m) =>
                          m['id'] == item &&
                          (m['reviewStatus'] ?? 'approved') == 'approved',
                    )
                    .firstOrNull?['name'] ??
                '';
      rows.add(
        PassportEntry(r, date, dish: name, rating: rating, cents: cents),
      );
    }

    for (final p in posts) {
      if (p.authorRestaurantId != null ||
          p.demo ||
          p.author != uid && p.author != 'me') {
        continue;
      }
      add(
        p.businessRestaurantId ?? 'demo-${p.restaurantId}',
        p.businessMenuItemId,
        p.createdAt,
      );
    }
    for (final m in reviews) {
      if (m['uid'] != uid || m['authorRestaurantId'] != null) continue;
      final date = m['createdAt'];
      add(
        m['rid'],
        m['itemId'],
        date is Timestamp
            ? date.toDate()
            : DateTime.tryParse('$date')?.toLocal(),
        rating: (m['rating'] as num?)?.toInt(),
        cents: ((m['paid'] as num?) == null
            ? null
            : ((m['paid'] as num) * 100).round()),
      );
    }
    for (final v in manual) {
      rows.add(
        PassportEntry(
          venues[v.venue.id] ?? v.venue,
          v.date,
          dish: v.dish,
          rating: v.rating,
          cents: v.cents,
          area: v.area,
          cuisine: v.cuisine,
        ),
      );
    }
    return FoodPassport(rows);
  }
}

abstract interface class PassportSource {
  Future<PassportHistory> load(String uid);
}

// Use only public projections and the signed-in user's existing activity.
// Page the catalog and limit concurrent branch reads. No new cloud writes.
class CloudPassportSource implements PassportSource {
  CloudPassportSource(this.remote);
  final FirestorePosts remote;
  @override
  Future<PassportHistory> load(String uid) async {
    final db = remote.db,
        venues = <String, Venue>{},
        reviews = <Map<String, dynamic>>[],
        posts = <FoodPost>[];
    final query = db
        .collection('publicRestaurants')
        .orderBy(FieldPath.documentId)
        .limit(12);
    var page = await query.get();
    while (page.docs.isNotEmpty) {
      await Future.wait(
        page.docs.map((doc) async {
          final r = Venue.public(doc.id, doc.data());
          if (!r.discoverable) return;
          venues[r.id] = r;
          for (final group in ['reviews', 'menuItemReviews']) {
            final result = await db
                .collection('restaurants')
                .doc(doc.id)
                .collection(group)
                .where('uid', isEqualTo: uid)
                .get();
            for (final row in result.docs) {
              reviews.add({...row.data(), 'rid': doc.id});
            }
          }
        }),
      );
      if (page.docs.length < 12) break;
      page = await query.startAfterDocument(page.docs.last).get();
    }
    var batch = await remote.profilePage(uid, saved: false);
    while (true) {
      posts.addAll(batch.posts);
      if (!batch.hasMore || batch.last == null) break;
      batch = await remote.profilePage(uid, saved: false, boundary: batch.last);
    }
    return PassportHistory(venues: venues, reviews: reviews, posts: posts);
  }
}

class PassportBook {
  String _key(String uid) => 'passport.v1.$uid';
  Future<List<PassportEntry>> read(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key(uid)) ?? [])
        .map(PassportEntry.decode)
        .toList();
  }

  Future<void> _pending = Future.value();
  Future<void> stamp(String uid, PassportEntry entry) {
    final task = _pending.then(
      (_) => writeAccountData(uid, () async {
        final entries = await read(uid);
        entries.removeWhere((v) => v.key == entry.key);
        entries.add(entry);
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setStringList(
          _key(uid),
          entries.map((v) => jsonEncode(v)).toList(),
        )) {
          throw StateError('passport');
        }
      }),
    );
    _pending = task.catchError((Object _) {});
    return task;
  }
}
