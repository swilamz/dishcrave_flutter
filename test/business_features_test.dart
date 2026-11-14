import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dishcrave_flutter/business.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/social_models.dart';

void main() {
  test('business restaurant IDs survive post serialization separately from sample IDs', () {
    final post = FoodPost(
      id: 'post-test',
      author: 'uid',
      caption: 'Food',
      category: 'Pasta',
      media: 'test.jpg',
      restaurantId: 3,
      businessRestaurantId: 'restaurant-uid',
    );
    final restored = FoodPost.fromJson(post.toJson());
    expect(restored.businessRestaurantId, 'restaurant-uid');
    expect(restored.restaurantId, 3);
  });
  testWidgets('verification statuses localized in both themes and directions', (
    tester,
  ) async {
    for (final locale in ['en', 'ar']) {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: dishcraveTheme(brightness),
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    Text(businessStatus(context, 'pending')),
                    Text(businessStatus(context, 'approved')),
                    Text(businessStatus(context, 'rejected')),
                    Text(businessStatus(context, 'changes_requested')),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(locale == 'en' ? 'Verified' : 'تم التحقق'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}
