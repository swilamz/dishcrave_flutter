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
      final listings = <Map<String, dynamic>>[
        for (final manifest in ['restaurants', 'expansion'])
          ...(jsonDecode(
                    File('data/alexandria_$manifest.json').readAsStringSync(),
                  )['restaurants']
                  as List)
              .cast<Map<String, dynamic>>(),
      ];
      expect(listings, hasLength(20));
      expect(
        restaurantLogoAssets.keys,
        unorderedEquals(listings.map((listing) => listing['id'])),
      );
      final initials = {'unknown-cafe': 'UC'};
      listings.add({'id': 'unknown-cafe', 'name': 'Unknown Cafe'});
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Wrap(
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
          final image = await decodeImageFromList(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
          expect(image.width, greaterThanOrEqualTo(64), reason: asset);
          image.dispose();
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
