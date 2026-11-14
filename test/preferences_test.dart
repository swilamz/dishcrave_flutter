import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/profile.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart' show launchSignedIn;

void main() {
  test('language and appearance restore offline', () async {
    SharedPreferences.setMockInitialValues({});
    final p = AppPreferences();
    await p.setLocale('ar');
    await p.setMode(ThemeMode.dark);
    final restored = AppPreferences();
    await restored.load();
    expect(restored.locale.languageCode, 'ar');
    expect(restored.mode, ThemeMode.dark);
  });
  testWidgets('switching language and theme preserves route and input', (
    tester,
  ) async {
    await launchSignedIn(tester);
    final context = tester.element(find.byKey(const ValueKey('nav-Profile')));
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()));
    await tester.pumpAndSettle();
    final input = find.byType(TextFormField).first;
    await tester.enterText(input, 'أحب الطعام — test');
    await AppPreferences.instance.setLocale('ar');
    await AppPreferences.instance.setMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(input).controller!.text,
      'أحب الطعام — test',
    );
    expect(Directionality.of(tester.element(input)), TextDirection.rtl);
    expect(Theme.of(tester.element(input)).brightness, Brightness.dark);
    expect(find.text('تعديل الملف الشخصي'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await AppPreferences.instance.setLocale('en');
    await AppPreferences.instance.setMode(ThemeMode.system);
  });
  testWidgets('Arabic settings remain usable at compact width', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: dishcraveTheme(Brightness.dark),
          home: const DishcraveSettings(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('اللغة'), findsOneWidget);
    expect(find.text('المظهر'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
