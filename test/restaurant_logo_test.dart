import 'dart:convert';
import 'dart:io';

import 'package:dishcrave_flutter/restaurant_logo.dart';
import 'package:dishcrave_flutter/restaurant_logo_assets.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'every Alexandria listing shows its bundled mark or trading-name initials',
    (tester) async {
      final data = jsonDecode(
        File('data/alexandria_restaurants.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final listings = (data['restaurants'] as List)
          .cast<Map<String, dynamic>>();
      final initials = <String, String>{
        'alex-balbaa-sidi-beshr': 'BV',
        'alex-bruxies-fouad': 'B',
        'alex-cilantro-alex-library': 'C',
        'alex-holmes-city-centre': 'HB',
        'alex-minouche-san-stefano': 'PM',
        'alex-mohamed-ahmed-raml': 'MA',
        'alex-sea-gull-el-max': 'SG',
        'alex-trianon-le-salon': 'T',
      };
      expect(listings, hasLength(10));
      expect([
        ...restaurantLogoAssets.keys,
        ...initials.keys,
      ], unorderedEquals(listings.map((listing) => listing['id'])));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Row(
              children: [
                for (final listing in listings)
                  RestaurantLogo(
                    RestaurantProfileData(listing['id'] as String, listing),
                    size: 32,
                    radius: 8,
                    decodeWidth: 128,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in initials.values) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.byType(Image), findsNWidgets(restaurantLogoAssets.length));
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        for (final asset in restaurantLogoAssets.values) {
          final bytes = await rootBundle.load(asset);
          expect(bytes.lengthInBytes, greaterThan(0), reason: asset);
        }
      });
    },
  );

  testWidgets('an uploaded logo has priority over the bundled mark', (
    tester,
  ) async {
    final restaurant = RestaurantProfileData('alex-delices-raml', {
      'name': 'Délices · Raml Station',
      'logoId': 'verified-owner-upload',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RestaurantLogo(
            restaurant,
            size: 44,
            radius: 10,
            decodeWidth: 132,
            imageBuilder: (id, fit, width) {
              expect(fit, BoxFit.contain);
              expect(width, 132);
              return Text(id);
            },
          ),
        ),
      ),
    );
    expect(find.text('verified-owner-upload'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
