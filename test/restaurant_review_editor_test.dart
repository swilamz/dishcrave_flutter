import 'package:dishcrave_flutter/restaurant_profile_repository.dart';

import 'dart:convert';

import 'package:dishcrave_flutter/business.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/review_stars.dart';
import 'package:dishcrave_flutter/restaurant_review_details.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final lang in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets('star rows, clear and recommendation $lang $brightness', (
        tester,
      ) async {
        final store = SocialStore()..profileUserId = 'viewer';
        addTearDown(store.dispose);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        for (final width in [390.0, 320.0]) {
          tester.view.physicalSize = Size(width, 700);
          await tester.pumpWidget(
            SocialScope(
              store: store,
              child: MaterialApp(
                key: ValueKey(width),
                locale: Locale(lang),
                theme: dishcraveTheme(brightness),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.5 : 1),
                    disableAnimations: width == 320,
                  ),
                  child: child!,
                ),
                home: const BusinessReviewEditor(id: 'test'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(BusinessReviewEditor)),
          );
          await tester.ensureVisible(find.byType(ExpansionTile));
          await tester.tap(find.byType(ExpansionTile));
          await tester.pumpAndSettle();
          double? x;
          for (final key in restaurantReviewAspects) {
            final label = find.text(restaurantReviewAspectLabel(l, key));
            final first = find.byKey(ValueKey('rating-$key-1'));
            final last = find.byKey(ValueKey('rating-$key-5'));
            await tester.ensureVisible(last);
            await tester.pumpAndSettle();
            expect(
              tester.getRect(label).overlaps(tester.getRect(first)),
              isFalse,
            );
            expect(tester.getSize(first).width, greaterThanOrEqualTo(44));
            expect(tester.getSize(first).height, greaterThanOrEqualTo(44));
            x ??= tester.getCenter(first).dx;
            expect(tester.getCenter(first).dx, x);
            expect(
              tester.getCenter(first).dx < tester.getCenter(last).dx,
              lang == 'en',
            );
            await tester.tap(last);
            await tester.pumpAndSettle();
            expect(tester.widget<IconButton>(last).isSelected, isTrue);
          }
          final yes = find.widgetWithText(ChoiceChip, l.reviewYes),
              no = find.widgetWithText(ChoiceChip, l.reviewNo);
          for (final choice in [yes, no, no]) {
            await tester.ensureVisible(choice);
            await tester.pumpAndSettle();
            final previous = tester
                .widget<ReviewFields>(find.byType(ReviewFields))
                .recommended;
            await tester.tap(choice);
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<ReviewFields>(find.byType(ReviewFields))
                  .recommended,
              choice == yes
                  ? true
                  : previous == false
                  ? null
                  : false,
            );
          }
          expect(tester.takeException(), isNull);
        }
      });
      testWidgets(
        'published attributes align across scores $lang $brightness',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(lang),
              theme: dishcraveTheme(brightness),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: SizedBox(
                  width: 220,
                  child: ReviewBreakdown(
                    scores: {
                      for (final (i, k) in restaurantReviewAspects.indexed)
                        k: i + 1,
                    },
                    recommended: true,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(ReviewBreakdown)),
          );
          final stars = find.byIcon(Icons.star_rounded);
          expect(stars, findsNWidgets(15));
          expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(10));
          double? start;
          for (final (i, key) in restaurantReviewAspects.indexed) {
            final row = find.bySemanticsLabel(
              l.reviewAspectScore(restaurantReviewAspectLabel(l, key), i + 1),
            );
            final filled = find.descendant(of: row, matching: stars);
            expect(filled, findsNWidgets(i + 1));
            start ??= tester.getCenter(filled.first).dx;
            expect(tester.getCenter(filled.first).dx, start);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'existing customer review preloads rating, recommendation and details for its author only',
    (tester) async {
      final store = SocialStore()..profileUserId = 'viewer';
      addTearDown(store.dispose);
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BusinessReviewEditor(
              id: 'cafe',
              initial: RestaurantFeedback('viewer', {
                'rating': 3,
                'text': 'Breakfast',
                'details': {'service': 4, 'recommended': true},
              }),
            ),
          ),
        ),
      );
      expect(find.text('Breakfast'), findsOneWidget);
      expect(
        tester
            .widgetList<IconButton>(find.byType(IconButton))
            .where((w) => w.isSelected == true),
        hasLength(1),
      );
      await tester.tap(find.byType(ExpansionTile));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('rating-service-4')))
            .isSelected,
        isTrue,
      );
      expect(
        tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).first.selected,
        isTrue,
      );
      store.profileUserId = 'other';
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BusinessReviewEditor(
              key: const ValueKey('other'),
              id: 'cafe',
              initial: RestaurantFeedback('viewer', {
                'rating': 3,
                'text': 'Breakfast',
              }),
            ),
          ),
        ),
      );
      expect(find.text('Breakfast'), findsNothing);
    },
  );

  testWidgets(
    'review requires an explicit rating and sends only chosen optional details',
    (tester) async {
      final store = SocialStore()..profileUserId = 'reviewer';
      addTearDown(store.dispose);
      final requests = <http.Request>[];
      final media = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'reviewer',
        token: () async => 'test-identity',
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"saved":true}', 200);
        }),
      );
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => BusinessReviewEditor(
                        id: 'canonical-cafe',
                        media: media,
                      ),
                    ),
                  ),
                  child: const Text('Open review'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open review'));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(BusinessReviewEditor)),
      );
      final save = find.widgetWithText(FilledButton, l.bizSave);
      await tester.enterText(find.byType(TextField), 'Good coffee.');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.tap(find.byTooltip(l.guestRating(4)));
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Good coffee.');
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      await tester.tap(find.text(l.reviewOptionalDetails));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      await tester.tap(find.byKey(const ValueKey('rating-taste-5')));
      await tester.pumpAndSettle();
      final service = find.byKey(const ValueKey('rating-service-3'));
      await tester.ensureVisible(service);
      await tester.tap(service);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(service).isSelected, isTrue);
      await tester.tap(service);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(service).isSelected, isFalse);
      final optional = find.text(l.reviewOptionalDetails);
      await tester.ensureVisible(optional);
      await tester.tap(optional);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        requests.single.url.path,
        '/v1/business/restaurants/canonical-cafe/reviews',
      );
      expect(jsonDecode(requests.single.body), {
        'rating': 4,
        'text': 'Good coffee.',
        'details': {'taste': 5},
      });
      expect(find.text('Open review'), findsOneWidget);
    },
  );
}
