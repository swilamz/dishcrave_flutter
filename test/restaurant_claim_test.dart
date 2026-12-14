import 'dart:convert';
import 'dart:io';

import 'package:dishcrave_flutter/business_claim.dart';
import 'package:dishcrave_flutter/business.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_listing_photo.dart';
import 'package:dishcrave_flutter/restaurant_picker.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _name = 'Directory Café';
final _available = RestaurantProfileData('alex-balbaa-sidi-beshr', {
  'name': _name,
  'listingKind': 'unclaimed',
  'verificationStatus': 'unclaimed',
  'claimable': true,
});
final _managed = RestaurantProfileData('managed', {
  'name': 'Managed restaurant',
  'listingKind': 'managed',
  'verificationStatus': 'approved',
  'claimable': false,
});
final _recovery = RestaurantProfileData('management-review', {
  'name': 'Recovery Café',
  'listingKind': 'managed',
  'verificationStatus': 'approved',
  'claimable': true,
});

Widget _app(Widget child, {String language = 'en'}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  home: child,
);

void main() {
  testWidgets('only business accounts see the optional claim action', (
    tester,
  ) async {
    final reviewer = SocialStore()..profileUserId = 'viewer';
    final owner = SocialStore()
      ..profileUserId = 'business-owner'
      ..accountKind = 'business';
    addTearDown(reviewer.dispose);
    addTearDown(owner.dispose);
    Future<void> showDashboard(SocialStore store) async {
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: _app(
            Scaffold(body: BusinessDraftDashboard(uid: store.profileUserId!)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showDashboard(reviewer);
    final l = AppLocalizations.of(
      tester.element(find.byType(BusinessDraftDashboard)),
    );
    expect(find.text(l.bizClaimExisting), findsNothing);
    await showDashboard(owner);
    expect(find.text(l.bizClaimExisting), findsOneWidget);
    expect(find.widgetWithText(FilledButton, l.bizSetup), findsOneWidget);
  });

  testWidgets('all ten directory records have bundled cover photos', (
    tester,
  ) async {
    final manifest = jsonDecode(
      File('data/alexandria_restaurants.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final restaurants = manifest['restaurants'] as List<dynamic>;
    expect(
      restaurantListingPhotos.keys,
      unorderedEquals(restaurants.map((r) => r['id'])),
    );
    expect(
      restaurantListingPhotos.values.where((p) => p.captureYear != null),
      hasLength(2),
    );
    for (final photo in restaurantListingPhotos.values) {
      final image = await tester.runAsync(() => rootBundle.load(photo.asset));
      expect(image!.lengthInBytes, greaterThan(0));
    }
  });

  testWidgets(
    'claim picker includes verified listings awaiting management review',
    (tester) async {
      final activeWithMarker = RestaurantProfileData('active-with-marker', {
        ..._managed.values,
        'name': 'Active owner',
        'managementReviewRequired': true,
      });
      final suspended = RestaurantProfileData('suspended', {
        ..._recovery.values,
        'name': 'Suspended listing',
        'suspended': true,
      });
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: RestaurantPicker(
              source: Stream.value([
                _available,
                _managed,
                _recovery,
                activeWithMarker,
                suspended,
              ]),
              claimableOnly: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_name), findsOneWidget);
      expect(find.text(_recovery.name), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(find.text(_managed.name), findsNothing);
      expect(find.text(activeWithMarker.name), findsNothing);
      expect(find.text(suspended.name), findsNothing);
    },
  );

  testWidgets(
    'all restaurant covers are image-only with separate bundled licenses',
    (tester) async {
      final notices = await tester.runAsync(
        () => restaurantImageLicenses().toList(),
      );
      expect(notices, hasLength(restaurantListingPhotos.length));
      for (final photo in restaurantListingPhotos.values) {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SizedBox(
                height: 160,
                child: RestaurantListingCover(photo: photo),
              ),
            ),
          ),
        );
        expect(find.byType(Image), findsOneWidget);
        expect(find.byType(Text), findsNothing);
        expect(find.byType(TextButton), findsNothing);
        expect(
          notices!.any((notice) {
            final text = notice.paragraphs.map((p) => p.text).join(' ');
            return text.contains(photo.author) &&
                text.contains(photo.source.toString()) &&
                text.contains(photo.licenseUrl.toString());
          }),
          isTrue,
        );
      }
    },
  );

  testWidgets(
    'Arabic claim form validates and keeps evidence after a failed request',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        _app(
          RestaurantClaimScreen(
            restaurant: _available,
            name: 'Test Owner',
            submit: (applicant, evidence) async {
              attempts++;
              expect(applicant, 'Test Owner');
              expect(evidence, 'Registration number 123456');
              throw StateError('Offline');
            },
          ),
          language: 'ar',
        ),
      );
      final l = AppLocalizations.of(tester.element(find.byType(Form)));
      final submit = find.widgetWithText(FilledButton, l.bizSubmit);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text(l.bizClaimEvidence), findsOneWidget);
      expect(attempts, 0);
      await tester.enterText(
        find.byType(TextFormField).last,
        'Registration number 123456',
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text(l.bizClaimFailure), findsOneWidget);
      expect(find.text('Registration number 123456'), findsOneWidget);
    },
  );
}
