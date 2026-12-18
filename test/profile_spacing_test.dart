import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final lang in ['en', 'ar']) {
    for (final width in [320.0, 1024.0]) {
      testWidgets('Profile and settings spacing $lang $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 660);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = SocialStore()
          ..name = 'Dina'
          ..bio = '  ';
        addTearDown(store.dispose);
        final l = await AppLocalizations.delegate.load(Locale(lang));
        Future<void> show(Widget page) async {
          await tester.pumpWidget(
            SocialScope(
              store: store,
              child: MaterialApp(
                locale: Locale(lang),
                theme: dishcraveTheme(
                  lang == 'ar' ? Brightness.dark : Brightness.light,
                ),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(1.5)),
                  child: child!,
                ),
                home: page,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await show(const Scaffold(body: ProfileScreen()));
        expect(find.text('  '), findsNothing);
        expect(
          tester
                  .getTopLeft(
                    find.widgetWithText(OutlinedButton, l.editProfile),
                  )
                  .dy -
              tester.getBottomLeft(find.text('Dina')).dy,
          16,
        );
        await tester.tap(find.text(l.followers));
        await tester.pumpAndSettle();
        expect(find.text(l.connectionNoFollowers), findsOneWidget);
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(find.text(l.connectionNoFollowers))).pop();
        await tester.pumpAndSettle();
        await show(const DishcraveSettings());
        expect(
          tester.getSize(find.byType(ListView).first).width,
          lessThanOrEqualTo(640),
        );
        await show(const EditProfileScreen());
        expect(
          tester.getSize(find.byType(ListView).first).width,
          lessThanOrEqualTo(640),
        );
        await tester.showKeyboard(find.byType(TextFormField).first);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
      });
    }
  }
}
