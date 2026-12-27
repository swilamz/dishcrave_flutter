import 'package:dishcrave_flutter/restaurant_discovery_filters.dart';
import 'package:dishcrave_flutter/restaurant_map_data.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const _address = 'Branch address';
const _evidence = {
  'address': _address,
  'sourceUrl': 'https://example.test/branch',
  'checkedAt': '2026-11-17',
};
const _week = {
  'mon': [],
  'tue': [],
  'wed': [],
  'thu': [],
  'fri': [],
  'sat': [],
  'sun': [
    {'start': '22:00', 'end': '02:00'},
  ],
};

RestaurantProfileData fixture({
  Map<String, Object?> fields = const {},
}) => RestaurantProfileData('cafe', {
  'name': 'Harbor Café',
  'city': 'الإسكندرية',
  'neighborhood': 'Corniche',
  'address': _address,
  'cuisine': 'Egyptian / Greek',
  'category': 'Coffee',
  'latitude': 31.22,
  'longitude': 29.94,
  'locationEvidence': {
    ..._evidence,
    'latitude': 31.22,
    'longitude': 29.94,
    'precision': 'branch',
    'sourceType': 'official_locator',
    'confidence': 'high',
    'method': 'Matched source branch address',
    'reviewer': 'Fixture reviewer',
  },
  'restaurantAvailability': 'operating',
  'availabilityEvidence': {..._evidence, 'availability': 'operating'},
  'diningEvidence': {
    ..._evidence,
    'options': ['takeaway'],
  },
  'dietaryEvidence': {
    ..._evidence,
    'options': ['vegan'],
  },
  'openingSchedule': {..._evidence, 'timezone': 'Africa/Cairo', 'week': _week},
  'menuItems': [
    {'id': 'coffee', 'name': 'Coffee', 'priceCents': 12000, 'currency': 'EGP'},
    {
      'id': 'imported',
      'name': 'Imported',
      'priceCents': 3000,
      'currency': 'USD',
    },
    {
      'id': 'pending',
      'name': 'Pending',
      'priceCents': 100,
      'currency': 'EGP',
      'reviewStatus': 'pending',
    },
  ],
  ...fields,
});

void main() {
  test(
    'Places and Map use the same evidence, budget and Arabic city filtering',
    () {
      final cafe = fixture();
      final time = DateTime.utc(2026, 11, 29, 23);
      const RestaurantFilters filters = (
        cuisine: 'Egyptian',
        neighborhood: 'Corniche',
        city: 'الاسكندريه',
        availability: 'operating',
        dining: 'takeaway',
        dietary: 'vegan',
        itemBudget: 15000,
        openNow: true,
      );
      expect(lowestPublishedEgpPrice(cafe), 12000);
      expect(matchesRestaurantFilters(cafe, filters, time), isTrue);
      final result = filterRestaurantMap(
        [cafe],
        'Harbor',
        'Coffee',
        filters: filters,
        now: time,
      );
      expect(result.matches, 1);
      expect(result.pins.single.restaurants.single.id, 'cafe');
      expect(
        matchesRestaurantFilters(
          fixture(fields: {'dietaryEvidence': null}),
          filters,
          time,
        ),
        isFalse,
      );
      expect(
        matchesRestaurantFilters(
          fixture(fields: {'availabilityEvidence': null}),
          filters,
          time,
        ),
        isFalse,
      );
      expect(
        matchesRestaurantFilters(
          fixture(fields: {'menuItems': []}),
          filters,
          time,
        ),
        isFalse,
      );
    },
  );

  test('overnight hours use local time and today’s exception only replaces today’s opening windows', () {
    final schedule = fixture().openingSchedule!;
    expect(schedule.isOpenAt(DateTime.utc(2026, 11, 29, 20)), isTrue);
    expect(schedule.isOpenAt(DateTime.utc(2026, 11, 29, 23)), isTrue);
    expect(schedule.isOpenAt(DateTime.utc(2026, 11, 30)), isFalse);
    expect(schedule.isOpenAt(DateTime.utc(2026, 11, 30, 20)), isFalse);
    final closed = fixture(
      fields: {
        'openingSchedule': {
          ..._evidence,
          'timezone': 'Africa/Cairo',
          'week': _week,
          'exceptions': {'2026-11-30': []},
        },
      },
    ).openingSchedule!;
    expect(closed.isOpenAt(DateTime.utc(2026, 11, 29, 23)), isTrue);
    expect(closed.isOpenAt(DateTime.utc(2026, 11, 30)), isFalse);
    final special = fixture(
      fields: {
        'openingSchedule': {
          ..._evidence,
          'timezone': 'Africa/Cairo',
          'week': _week,
          'exceptions': {
            '2026-11-29': [
              {'start': '23:00', 'end': '03:00'},
            ],
            '2026-11-30': [
              {'start': '12:00', 'end': '14:00'},
            ],
          },
        },
      },
    ).openingSchedule!;
    expect(special.isOpenAt(DateTime.utc(2026, 11, 30, 0, 59)), isTrue);
    expect(special.isOpenAt(DateTime.utc(2026, 11, 30, 1)), isFalse);
    expect(special.isOpenAt(DateTime.utc(2026, 11, 30, 10)), isTrue);
  });

  test('unknown or unverified opening hours do not get an open-now label', () {
    expect(
      fixture(fields: {'hours': 'Always open', 'openingSchedule': null})
          .openingSchedule,
      isNull,
    );
    expect(
      fixture(
        fields: {
          'openingSchedule': {
            ..._evidence,
            'address': 'Old branch address',
            'timezone': 'Africa/Cairo',
            'week': _week,
          },
        },
      ).openingSchedule,
      isNull,
    );
    expect(
      fixture(
        fields: {
          'openingSchedule': {
            ..._evidence,
            'timezone': 'Invalid/Schedule',
            'week': _week,
          },
        },
      ).openingSchedule,
      isNull,
    );
  });
}
