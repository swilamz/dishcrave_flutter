import 'dart:math';

import 'package:latlong2/latlong.dart';

import 'restaurant_profile_repository.dart';

enum Craving { comfort, light, pizza, newDish, coffee, sweet, street }

enum PickMeal { breakfast, lunch, dinner }

class PickDish {
  PickDish(this.place, this.item);
  final RestaurantProfileData place;
  final Map<String, dynamic> item;
  String get id => item['id'];
  String get key => '${place.id}:$id';
  String get name => item['name'];
  String get category => item['category'] ?? '';
  String get area =>
      place.neighborhood.isEmpty ? place.branch : place.neighborhood;
  int? get price => item['priceCents'];
  bool get tried => item['tried'] == true;
  bool get familiar =>
      tried || item['bookmarked'] == true || item['preferred'] == true;
  double? km;

  static List<PickDish> decode(Map<String, dynamic> data) {
    final rows = <PickDish>[];
    for (final row
        in (data['restaurants'] as List).cast<Map<String, dynamic>>()) {
      final place = RestaurantProfileData.public(row['id'], row);
      if (!place.discoverable) continue;
      for (final item
          in (row['menuItems'] as List).cast<Map<String, dynamic>>()) {
        rows.add(PickDish(place, item));
      }
    }
    return rows;
  }

  static final _arabicMarks = RegExp(r'[\u0640\u064B-\u065F\u0670]');
  static final _sweetWord = RegExp(
    r'(?:^|[^\p{L}\p{M}\p{N}_])(?:ال)?حلو(?:يات|ى|ة)?(?![\p{L}\p{M}\p{N}_])',
    unicode: true,
  );
  static final _fulWord = RegExp(
    r'(?:^|[^\p{L}\p{M}\p{N}_])ful(?![\p{L}\p{M}\p{N}_])',
    unicode: true,
  );

  bool matches(Craving c) {
    final text = '$category $name'.toLowerCase();
    return switch (c) {
      Craving.comfort => RegExp(
        'grill|burger|chicken|rice|pizza|pasta|kofta|برجر|دجاج|مشوي|بيتزا|كفتة',
      ).hasMatch(text),
      Craving.light => RegExp(
        'salad|soup|bakery|sandwich|سلط|شورب|مخبوز',
      ).hasMatch(text),
      Craving.pizza => RegExp(
        'pizza|pasta|alfredo|spaghetti|بيتزا|مكرون|باستا',
      ).hasMatch(text),
      Craving.coffee => RegExp(
        'coffee|latte|drink|tea\\b|juice|قهو|لاتيه|عصير|شاي',
      ).hasMatch(text),
      Craving.sweet =>
        _sweetWord.hasMatch(text.replaceAll(_arabicMarks, '')) ||
            RegExp('dessert|cake|eclair|chocolate|sweet|frappuccino|كيك|شوكولا')
                .hasMatch(text),
      Craving.street =>
        _fulWord.hasMatch(text) ||
            RegExp(
              'falafel|koshari|shawarma|sandwich|burger|street|فول|فلافل|طعمية|شاورما|كشري',
            ).hasMatch(text),
      Craving.newDish => !tried,
    };
  }
}

class PickFilters {
  final cravings = <Craving>{};
  int? budget;
  String? area, dining, diet;
  PickMeal? meal;
  bool open = false;
  LatLng? origin;
  static const bounds = [0, 10000, 20000, 35000, 50000];

  bool accepts(PickDish dish, DateTime now) {
    if (dish.item['disliked'] == true) return false;
    final r = dish.place;
    if ([
      'temporarily_closed',
      'permanently_closed',
    ].contains(r.verifiedAvailability)) {
      return false;
    }
    if (area != null && dish.area != area) return false;
    if (open && r.openingSchedule?.isOpenAt(now) != true) return false;
    if (dining != null &&
        !r.verifiedOptions('diningEvidence').contains(dining)) {
      return false;
    }
    if (diet != null && !r.verifiedOptions('dietaryEvidence').contains(diet)) {
      return false;
    }
    if (budget case final b?) {
      final price = dish.price;
      if (dish.item['currency'] != 'EGP' ||
          price == null ||
          price < bounds[b] ||
          (b + 1 < bounds.length && price >= bounds[b + 1])) {
        return false;
      }
    }
    dish.km = null;
    if (origin case final point?) {
      final pin = r.coordinates;
      if (pin == null) return false;
      dish.km =
          const Distance()(point, LatLng(pin.latitude, pin.longitude)) / 1000;
      if (dish.km! > 5) return false;
    }
    final breakfast = RegExp('breakfast|bakery|فطار|فطور')
        .hasMatch(dish.category.toLowerCase());
    if (meal == PickMeal.breakfast &&
        !breakfast &&
        !dish.matches(Craving.coffee)) {
      return false;
    }
    if ((meal == PickMeal.lunch || meal == PickMeal.dinner) &&
        (breakfast ||
            dish.matches(Craving.coffee) ||
            dish.matches(Craving.sweet))) {
      return false;
    }
    return cravings.isEmpty || cravings.any(dish.matches);
  }
}

// Re-rank locally so neither coordinates nor filter changes leave the device.
List<PickDish> pickDishes(
  List<PickDish> dishes,
  PickFilters filters, {
  required DateTime now,
  Set<String> previous = const {},
  Set<String> followed = const {},
  String neighborhoods = '',
  int rotation = 0,
}) {
  final areas = neighborhoods
      .toLowerCase()
      .split(RegExp(r'[/·،,\n]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet();
  final pool = dishes.where((d) => filters.accepts(d, now)).toList();
  final choices = <PickDish>[];
  final random = Random(rotation);
  final variation = {
    for (final d in pool) d.key: random.nextDouble() * (rotation == 0 ? 1 : 14),
  };
  double score(PickDish d) {
    final breakfast = RegExp('breakfast|bakery|coffee|فطور|قهوة')
        .hasMatch(d.category.toLowerCase());
    final mealBoost = switch (filters.meal) {
      PickMeal.lunch
          when d.matches(Craving.light) || d.matches(Craving.street) =>
        8,
      PickMeal.dinner
          when d.matches(Craving.comfort) ||
              d.category.toLowerCase() == 'seafood' =>
        8,
      null when now.hour < 11 && breakfast => 4,
      _ => 0,
    };
    return (d.item['score'] as num).toDouble() +
        variation[d.key]! +
        (filters.cravings.isEmpty
            ? 0
            : 25 *
                  filters.cravings.where(d.matches).length /
                  filters.cravings.length) +
        (d.km != null
            ? 10 - 2 * d.km!
            : areas.contains(d.area.toLowerCase())
            ? 10
            : 0) +
        (followed.contains(d.place.id) ? 5 : 0) +
        mealBoost +
        (d.price != null ? 3 : 0) +
        (choices.length == 1 && !d.tried ? 12 : 0) +
        (choices.length == 2 && !d.familiar ? 18 : 0) -
        (choices.any((x) => x.place.id == d.place.id) ? 120 : 0) -
        (choices.any(
              (x) => x.category.toLowerCase() == d.category.toLowerCase(),
            )
            ? 12
            : 0) -
        (previous.contains(d.key) ? 400 : 0);
  }

  while (pool.isNotEmpty && choices.length < 3) {
    final best = pool.reduce((a, b) => score(a) >= score(b) ? a : b);
    choices.add(best);
    pool.removeWhere((d) => d.key == best.key);
  }
  return choices;
}
