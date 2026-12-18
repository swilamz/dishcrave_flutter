import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/data.dart';
import 'package:dishcrave_flutter/discovery.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final lang in ['en', 'ar']) {
    testWidgets('At the table tabs and review sheet fit $lang', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final s = SocialStore(demoContent: true);
      addTearDown(s.dispose);
      final l = await AppLocalizations.delegate.load(Locale(lang));
      await tester.pumpWidget(
        SocialScope(
          store: s,
          child: MaterialApp(
            locale: Locale(lang),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: dishcraveTheme(Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.45)),
              child: child!,
            ),
            home: RestaurantDiscovery(restaurants.first),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final text in [
        l.demoStories,
        l.bizMenu,
        l.demoAbout,
        l.demoReviews,
        l.ui71,
      ]) {
        final item = find.text(text).first;
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.byType(ReviewSheet), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 272);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
