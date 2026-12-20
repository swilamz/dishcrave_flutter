import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/taste_match.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Db extends Fake implements FirebaseFirestore {}

final match = {
  'name': 'Alexandria food reviewer',
  'uid': 'peer',
  'handle': 'alex',
  'count': 5,
  'overlap': 2,
  'score': 85,
  'dishes': [
    for (var i = 0; i < 4; i++)
      {
        'name': 'Margherita pizza $i',
        'itemId': 'food$i',
        'restaurant': 'Pizza Minouche',
        'restaurantId': 'minouche',
        'rating': 4,
        'peerRating': 5,
      },
  ],
  'places': [
    {
      'restaurant': 'Pizza Minouche',
      'restaurantId': 'minouche',
      'rating': 3,
      'peerRating': 4,
    },
  ],
};

void main() {
  for (final locale in ['ar', 'en']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Taste sheet aligns at 320pt with large text $locale $brightness',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(320, 740);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: dishcraveTheme(brightness),
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.6)),
                child: child!,
              ),
              home: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [TasteProfileCard(match: TasteMatch(match))],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('85%'), findsOneWidget);
          await tester.tap(find.text('85%'));
          await tester.pumpAndSettle();
          final l = AppLocalizations.of(
            tester.element(find.byType(TasteDetails)),
          );
          expect(find.text(l.tasteDishes), findsOneWidget);
          final scrollable = find
              .descendant(
                of: find.byType(TasteDetails),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text('Margherita pizza 0'),
            100,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          final mine = tester.getCenter(find.text('4').first);
          final theirs = tester.getCenter(find.text('5').first);
          expect(mine.dy, closeTo(theirs.dy, .1));
          expect(mine.dx < theirs.dx, locale == 'en');
          await tester.scrollUntilVisible(
            find.text(l.tastePlaces),
            150,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          expect(find.text(l.tastePlaces), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final locale in ['en', 'ar']) {
    testWidgets(
      'iOS privacy switch alignment, persistence and no redundant fetch in $locale',
      (tester) async {
        var reads = 0;
        var enabled = true;
        tester.view.physicalSize = const Size(320, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = LocalMediaClient(
          baseUrl: 'https://media.example.test',
          token: () async => 'test',
          userId: () => 'viewer',
          client: MockClient((request) async {
            expect(request.headers['authorization'], 'Bearer test');
            if (request.url.path.endsWith('preferences')) {
              if (request.method == 'PUT') {
                enabled = jsonDecode(request.body)['enabled'];
              }
              return http.Response(jsonEncode({'enabled': enabled}), 200);
            }
            expect(request.url.queryParameters['target'], 'peer');
            reads++;
            return http.Response(
              jsonEncode({
                'matches': [match],
              }),
              200,
            );
          }),
        );
        final store = SocialStore(
          remotePosts: FirestorePosts(firestore: _Db(), media: client),
        )..profileUserId = 'viewer';
        addTearDown(store.dispose);
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              locale: Locale(locale),
              theme: dishcraveTheme(
                locale == 'en' ? Brightness.light : Brightness.dark,
              ).copyWith(platform: TargetPlatform.iOS),
              home: Scaffold(
                body: ListTileTheme.merge(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  horizontalTitleGap: 12,
                  minLeadingWidth: 24,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: const [
                      TasteSection(target: 'peer'),
                      ListTile(
                        leading: Icon(Icons.lock_outline, size: 22),
                        title: Text('Privacy'),
                      ),
                      TasteSetting(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('85%'), findsOneWidget);
        store.toggle(store.liked, 'post');
        await tester.pumpAndSettle();
        expect(reads, 1);
        expect(find.byType(CupertinoSwitch), findsNothing);
        expect(find.byType(Switch), findsOneWidget);
        final l = AppLocalizations.of(
          tester.element(find.byType(TasteSetting)),
        );
        final start = locale == 'en' ? tester.getTopLeft : tester.getTopRight;
        final title = find.descendant(
          of: find.byType(TasteSetting),
          matching: find.text(l.tasteMatch),
        );
        expect(start(title).dx, start(find.text('Privacy')).dx);
        expect(start(find.text(l.tastePrivacy)).dx, start(title).dx);
        expect(
          tester.getCenter(find.byIcon(Icons.restaurant_menu_outlined)).dx,
          tester.getCenter(find.byIcon(Icons.lock_outline)).dx,
        );
        await tester.tap(find.byType(SwitchListTile));
        await tester.pumpAndSettle();
        expect(enabled, isFalse);
        expect(find.text('85%'), findsNothing);
      },
    );
  }
}
