import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/data.dart';
import 'package:dishcrave_flutter/demo_map.dart';
import 'package:dishcrave_flutter/auth.dart';

import 'dishcrave_flow_test.dart';

void main() {
  test('refresh keeps the sample feed stable and does not overlap', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore(demoContent: true);
    await s.load();
    final before = s.recommended.map((p) => p.id).toList();
    final first = s.refreshFeed();
    final second = s.refreshFeed();
    expect(identical(first, second), isTrue);
    await first;
    expect(s.feedOnline, isFalse);
    expect(s.recommended.map((p) => p.id).toList(), before);
    await s.publish(
      FoodPost(
        id: 'new',
        author: 'me',
        media: 'assets/food/pasta.jpg',
        caption: 'New',
        category: 'Pasta',
      ),
    );
    expect(s.recommended.first.id, 'new');
    expect(s.recommended.map((p) => p.id), contains('dessert'));
    expect(s.recommended.map((p) => p.id).toSet().length, s.posts.length);
    s.dispose();
  });
  test('meal reviews retain restaurant, meal and price paid', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore();
    await s.load();
    s.review(1, 'Great burger', 5, dishId: 10, paid: 14);
    await s.persist();
    final restored = SocialStore();
    await restored.load();
    expect(restored.reviews['1']!.single['dishId'], 10);
    expect(restored.reviews['1']!.single['paid'], 14);
    expect(restored.reviews['0'], isNull);
    expect(
      () => s.review(0, 'Wrong restaurant', 4, dishId: 10),
      throwsArgumentError,
    );
    s.dispose();
    restored.dispose();
  });
  testWidgets('demo map opens the selected restaurant', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore();
    await s.load();
    await tester.pumpWidget(
      SocialScope(
        store: s,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: NearbyDemoMap(places: restaurants)),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('map-place-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Grill House'));
    await tester.pumpAndSettle();
    expect(find.text('At the table'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
  testWidgets('Google sign-in uses the connected account service', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore();
    await s.load();
    AuthSession? session;
    await tester.pumpWidget(
      SocialScope(
        store: s,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AuthScreen(
            repository: FakeAuth(),
            onAuthenticated: (value) {
              session = value;
            },
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Continue with Google'), 250);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(session?.provider, 'google');
    expect(s.previewSession, isFalse);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
