import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/dish_plate_icon.dart';
import 'package:dishcrave_flutter/inline_loading.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in ['en', 'ar']) {
    testWidgets('Plate indicator respects motion and progress in $locale', (
      tester,
    ) async {
      Future<void> show({bool still = false, double? value}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dishcraveTheme(
              locale == 'ar' ? Brightness.dark : Brightness.light,
            ),
            locale: Locale(locale),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Center(
                child: SizedBox(
                  width: 40,
                  child: InlineLoading(compact: true, value: value),
                ),
              ),
            ),
          ),
        );
      }

      await show();
      final plates = find.byType(DishPlateIcon);
      expect(plates, findsNWidgets(3));
      final position = tester.getCenter(plates.first);
      await tester.pump(const Duration(milliseconds: 650));
      expect(tester.getCenter(plates.first).dy, lessThan(position.dy));
      await show(still: true);
      await tester.pumpAndSettle();
      expect(tester.getCenter(plates.first), position);
      await show(value: .42);
      expect(plates, findsNWidgets(3));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.getSemantics(find.byType(InlineLoading)).value, '42%');
      final start = tester.getCenter(plates.first);
      await tester.pump(const Duration(milliseconds: 650));
      expect(tester.getCenter(plates.first).dy, isNot(start.dy));
      expect(tester.takeException(), isNull);
    });
  }
}
