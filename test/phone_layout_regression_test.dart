import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/phone_number_input.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'menu_scanner_and_phone_auth_test.dart' show MockAuthRepo;

Widget app({
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double scale = 1,
  MockAuthRepo? repo,
}) => MaterialApp(
  locale: locale,
  theme: dishcraveTheme(brightness).copyWith(platform: TargetPlatform.iOS),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: AuthScreen(repository: repo ?? MockAuthRepo(), onAuthenticated: (_) {}),
);

Future<void> openPhone(WidgetTester tester) async {
  final button = find.widgetWithIcon(OutlinedButton, Icons.phone_outlined);
  // BrandIcon contains Icon, so use its localized label instead.
  final l = AppLocalizations.of(tester.element(find.byType(AuthScreen).first));
  final phone = find.text(l.ui20);
  await tester.ensureVisible(phone);
  await tester.tap(phone);
  await tester.pumpAndSettle();
  expect(find.byType(PhoneNumberInput), findsOneWidget);
  expect(button, findsNothing); // The welcome route is now offstage.
}

void main() {
  test(
    'phone normalization preserves national digits and accepts Arabic digits',
    () {
      expect(internationalPhoneNumber('+20', '01012345678'), '+201012345678');
      expect(internationalPhoneNumber('+20', '٢٠١٠١٢٣٤٥٦٧٨'), '+201012345678');
      expect(
        internationalPhoneNumber('+20', '+20 101 234 5678'),
        '+201012345678',
      );
      expect(
        internationalPhoneNumber('+44', '0044 7700 900123'),
        '+447700900123',
      );
      expect(internationalPhoneNumber('+1', '2025550123'), '+12025550123');
      expect(internationalPhoneNumber('+20', '2012345678'), '+202012345678');
    },
  );

  testWidgets(
    'phone uses an iOS route; edge swipe and arrow preserve the draft',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await openPhone(tester);
      final phone = find.byKey(const ValueKey('phone-number'));
      await tester.tap(phone);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(phone, '1012345678');
      final context = tester.element(find.byType(PhoneNumberInput));
      expect(ModalRoute.of(context), isA<CupertinoPageRoute<AuthSession>>());
      await tester.dragFrom(const Offset(1, 250), const Offset(650, 0));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneNumberInput), findsNothing);
      await openPhone(tester);
      expect(
        tester.widget<TextFormField>(phone).controller!.text,
        '1012345678',
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneNumberInput), findsNothing);
    },
  );

  testWidgets(
    'country picker updates the prefix without losing the phone draft',
    (tester) async {
      final repo = MockAuthRepo();
      await tester.pumpWidget(app(repo: repo));
      await tester.pumpAndSettle();
      await openPhone(tester);
      await tester.enterText(
        find.byKey(const ValueKey('phone-number')),
        '7700900123',
      );
      await tester.tap(find.byKey(const ValueKey('phone-country')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('United Kingdom'));
      await tester.pumpAndSettle();
      expect(find.text('🇬🇧 +44'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('phone-number')))
            .controller!
            .text,
        '7700900123',
      );
      await tester.tap(find.text('Send verification code'));
      await tester.pumpAndSettle();
      expect(repo.sentPhone, '+447700900123');
    },
  );

  for (final width in [320.0, 390.0, 430.0]) {
    for (final locale in ['en', 'ar']) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'phone layout $width $locale $brightness with large text and keyboard',
          (tester) async {
            tester.view.physicalSize = Size(width, width == 320 ? 568 : 932);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            await tester.pumpWidget(
              app(locale: Locale(locale), brightness: brightness, scale: 1.4),
            );
            await tester.pumpAndSettle();
            await openPhone(tester);
            final country = find.byKey(const ValueKey('phone-country'));
            final field = find.byKey(const ValueKey('phone-number'));
            final countryRect = tester.getRect(country),
                phoneRect = tester.getRect(field);
            expect(countryRect.top, closeTo(phoneRect.top, 1));
            expect(countryRect.width, lessThan(phoneRect.width));
            expect(countryRect.right, lessThan(phoneRect.left));
            expect(countryRect.height, closeTo(phoneRect.height, 2));
            expect(
              tester.getTopLeft(find.byType(BrandLogo).last).dy,
              lessThan(65),
            );
            final input = find.descendant(
              of: field,
              matching: find.byType(TextField),
            );
            expect(
              tester.widget<TextField>(input).textDirection,
              TextDirection.ltr,
            );
            await tester.ensureVisible(field);
            await tester.tap(field);
            await tester.pump();
            expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
            tester.view.viewInsets = const FakeViewPadding(bottom: 250);
            await tester.pumpAndSettle();
            final l = AppLocalizations.of(tester.element(field));
            await tester.ensureVisible(find.text(l.ui69));
            await tester.pumpAndSettle();
            expect(
              tester.getRect(find.text(l.ui69)).bottom,
              lessThan(tester.view.physicalSize.height - 250),
            );
            expect(tester.takeException(), isNull);
            tester.view.resetViewInsets();
          },
        );
      }
    }
  }
}
