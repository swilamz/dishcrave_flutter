import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/data.dart';
import 'package:dishcrave_flutter/demo_map.dart';
import 'package:dishcrave_flutter/auth.dart';

void main() {
  test(
    'refresh mixes recent and trending and changes the selection order',
    () async {
      SharedPreferences.setMockInitialValues({});
      final s = SocialStore();
      await s.load();
      final before = s.recommended.map((p) => p.id).toList();
      await s.refreshFeed();
      expect(s.recommended.map((p) => p.id).toList(), isNot(before));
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
    },
  );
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
  testWidgets('Google demo entry creates a local guest session', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore();
    await s.load();
    await tester.pumpWidget(
      SocialScope(
        store: s,
        child: MaterialApp(
          home: AuthScreen(
            repository: UnconfiguredAuthRepository(),
            onAuthenticated: (_) {
              fail('Demo must not authenticate remotely');
            },
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('Continue with Google · Demo'),
      250,
    );
    await tester.tap(find.text('Continue with Google · Demo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue demo'));
    await tester.pumpAndSettle();
    expect(s.previewSession, true);
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
