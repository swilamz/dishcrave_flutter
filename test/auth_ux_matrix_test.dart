import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/phone_number_input.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart' show FakeAuth;

class CodeRecordingAuth extends FakeAuth {
  String? code;
  @override
  Future<AuthSession> verifyPhoneCode(String phone, String value) async {
    code = value;
    return super.verifyPhoneCode(phone, value);
  }
}

Widget host(
  Widget home, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => MaterialApp(
  key: ValueKey('$locale-$brightness-$textScale'),
  theme: dishcraveTheme(brightness).copyWith(platform: TargetPlatform.iOS),
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

Future<void> openPhone(WidgetTester tester) async {
  final l = AppLocalizations.of(tester.element(find.byType(AuthScreen).last));
  final button = find.text(l.ui20);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void viewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

void main() {
  for (final label in ['Create an account', 'Log in']) {
    testWidgets(
      '$label supports native edge swipe, arrow back and draft recovery',
      (tester) async {
        viewport(tester, const Size(393, 852));
        await tester.pumpWidget(
          host(AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {})),
        );
        Future<void> open() async {
          final entry = find.text(label);
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pumpAndSettle();
        }

        await open();
        final email = find.byType(TextFormField).at(label == 'Log in' ? 0 : 1);
        expect(
          ModalRoute.of(tester.element(email)),
          isA<CupertinoPageRoute<AuthSession>>(),
        );
        await tester.enterText(email, 'swipe@example.com');
        await tester.dragFrom(const Offset(1, 240), const Offset(350, 0));
        await tester.pumpAndSettle();
        expect(find.byType(TextFormField), findsNothing);
        await open();
        expect(
          tester.widget<TextFormField>(email).controller!.text,
          'swipe@example.com',
        );
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(TextFormField), findsNothing);
        await open();
        expect(
          tester.widget<TextFormField>(email).controller!.text,
          'swipe@example.com',
        );
      },
    );
  }
  testWidgets('Arabic verification digits reach Firebase as ASCII digits', (
    tester,
  ) async {
    viewport(tester, const Size(430, 932));
    final repo = CodeRecordingAuth();
    await tester.pumpWidget(
      host(AuthScreen(repository: repo, onAuthenticated: (_) {})),
    );
    await openPhone(tester);
    await tester.enterText(
      find.byKey(const ValueKey('phone-number')),
      '١٠١٢٣٤٥٦٧٨',
    );
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '١٢٣٤٥٦');
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();
    expect(repo.code, '123456');
  });
  test(
    'phone normalization handles national, international and Arabic digits',
    () {
      expect(internationalPhoneNumber('+20', '010 1234 5678'), '+201012345678');
      expect(
        internationalPhoneNumber('+20', '+20 10 1234 5678'),
        '+201012345678',
      );
      expect(
        internationalPhoneNumber('+20', '00201012345678'),
        '+201012345678',
      );
      expect(internationalPhoneNumber('+20', '201012345678'), '+201012345678');
      expect(internationalPhoneNumber('+20', '٠١٠١٢٣٤٥٦٧٨'), '+201012345678');
      expect(internationalPhoneNumber('+1', '1234567890'), '+11234567890');
      expect(internationalPhoneNumber('+966', '0501234567'), '+966501234567');
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(393, 852),
    const Size(430, 932),
  ]) {
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      for (final brightness in Brightness.values) {
        testWidgets('phone row and header fit $size $locale $brightness', (
          tester,
        ) async {
          viewport(tester, size);
          await tester.pumpWidget(
            host(
              AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {}),
              locale: locale,
              brightness: brightness,
            ),
          );
          await openPhone(tester);
          final country = find.byKey(const ValueKey('phone-country'));
          final number = find.byKey(const ValueKey('phone-number'));
          final c = tester.getRect(country), n = tester.getRect(number);
          expect(c.right, lessThan(n.left));
          expect(c.width, lessThan(n.width));
          expect((c.top - n.top).abs(), lessThan(2));
          expect((c.height - n.height).abs(), lessThan(2));
          expect(
            tester.getTopLeft(find.byType(BrandLogo).last).dy,
            lessThan(80),
          );
          final input = find.descendant(
            of: number,
            matching: find.byType(TextField),
          );
          await tester.tap(number);
          await tester.pump();
          expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
          expect(tester.testTextInput.isVisible, isTrue);
          expect(
            tester.widget<TextField>(input).textDirection,
            TextDirection.ltr,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        });
      }
    }
  }

  testWidgets('country picker, back arrow and iOS edge swipe preserve drafts', (
    tester,
  ) async {
    viewport(tester, const Size(393, 852));
    await tester.pumpWidget(
      host(AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {})),
    );
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'keep@example.com',
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await openPhone(tester);
    final route = ModalRoute.of(
      tester.element(find.byKey(const ValueKey('phone-number'))),
    );
    expect(route, isA<CupertinoPageRoute<AuthSession>>());
    await tester.enterText(
      find.byKey(const ValueKey('phone-number')),
      '501234567',
    );
    await tester.tap(find.byKey(const ValueKey('phone-country')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saudi Arabia'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+966'), findsWidgets);
    await tester.dragFrom(const Offset(1, 220), const Offset(340, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('phone-number')), findsNothing);
    await openPhone(tester);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('phone-number')))
          .controller!
          .text,
      '501234567',
    );
    expect(find.textContaining('+966'), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(1))
          .controller!
          .text,
      'keep@example.com',
    );
  });

  testWidgets('large Arabic text and keyboard do not overflow phone auth', (
    tester,
  ) async {
    viewport(tester, const Size(320, 568));
    await tester.pumpWidget(
      host(
        AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {}),
        locale: const Locale('ar'),
        brightness: Brightness.dark,
        textScale: 1.5,
      ),
    );
    await openPhone(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('phone-number')));
    await tester.tap(find.byKey(const ValueKey('phone-number')));
    await tester.pump();
    final input = find.descendant(
      of: find.byKey(const ValueKey('phone-number')),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('phone-number')),
      '١٠١٢٣٤٥٦٧٨',
    );
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'comment send state, pointer focus, sizing and single submission $brightness',
      (tester) async {
        viewport(tester, const Size(393, 852));
        SharedPreferences.setMockInitialValues({});
        final store = SocialStore();
        await store.load();
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: host(
              Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showComments(context, criticDemo),
                    child: const Text('Open'),
                  ),
                ),
              ),
              brightness: brightness,
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final send = find.byKey(const ValueKey('send-comment'));
        expect(tester.widget<IconButton>(send).onPressed, isNull);
        final input = find.byType(TextField);
        await tester.tap(input);
        await tester.enterText(input, '    ');
        await tester.pump();
        expect(tester.widget<IconButton>(send).onPressed, isNull);
        await tester.enterText(input, 'One comment فقط');
        tester.view.viewInsets = const FakeViewPadding(bottom: 336);
        await tester.pumpAndSettle();
        expect(tester.widget<IconButton>(send).onPressed, isNotNull);
        expect(tester.getSize(send), const Size(48, 48));
        expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(516));
        final icon = find.descendant(
          of: send,
          matching: find.byIcon(Icons.arrow_upward),
        );
        expect(
          tester.widget<Icon>(icon).color,
          dishcraveTheme(brightness).colorScheme.onPrimary,
        );
        final gesture = await tester.startGesture(tester.getCenter(send));
        await tester.pump();
        expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text('One comment فقط'), findsOneWidget);
        expect(tester.widget<TextField>(input).controller!.text, isEmpty);
        expect(tester.widget<IconButton>(send).onPressed, isNull);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        store.dispose();
      },
    );
  }
}
