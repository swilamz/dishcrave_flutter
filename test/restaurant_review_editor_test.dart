import 'package:dishcrave_flutter/restaurant_profile_repository.dart';

import 'dart:convert';

import 'package:dishcrave_flutter/business.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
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
      expect(find.text('4'), findsWidgets);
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
      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('5').last);
      await tester.pumpAndSettle();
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
