import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/profile.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dishcrave_flow_test.dart' show launchSignedIn;

void main() {
  testWidgets('Arabic activity lets users return from empty filters', (
    tester,
  ) async {
    final store = SocialStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: ActivityScreen()),
        ),
      ),
    );
    await tester.tap(find.text('التعليقات'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد أنشطة تطابق هذا الفلتر.'), findsOneWidget);
    await tester.tap(find.text('عرض كل الأنشطة'));
    await tester.pumpAndSettle();
    expect(find.text('عرض كل الأنشطة'), findsNothing);
    expect(
      tester.widget<ChoiceChip>(find.byType(ChoiceChip).first).selected,
      isTrue,
    );
  });

  for (final language in ['en', 'ar']) {
    testWidgets(
      'Profile actions adapt to narrow and short screens in $language',
      (tester) async {
        final store = SocialStore();
        addTearDown(store.dispose);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 700);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: dishcraveTheme(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(body: ProfileScreen(onSignOut: () async {})),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(ProfileScreen)),
        );
        for (final label in [l.posts, l.saved, l.places]) {
          final button = find.widgetWithText(TextButton, label);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          final text = find.descendant(of: button, matching: find.text(label));
          final paragraph = tester.renderObject<RenderParagraph>(text);
          expect(
            paragraph
                .getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: label.length),
                )
                .map((box) => box.top)
                .toSet(),
            hasLength(1),
          );
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        }
        tester.view.physicalSize = const Size(560, 260);
        await tester.pumpAndSettle();
        final menu = find.byKey(const ValueKey('profile-menu'));
        await tester.scrollUntilVisible(menu, -180);
        await tester.pumpAndSettle();
        await tester.tap(menu);
        await tester.pumpAndSettle();
        final logout = find.byKey(const ValueKey('menu-signout'));
        await tester.ensureVisible(logout);
        await tester.pumpAndSettle();
        expect(logout.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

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
  for (final language in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets('Settings group spacing and pickers $language $brightness', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        addTearDown(() => AppPreferences.instance.setLocale('en'));
        final store = SocialStore();
        addTearDown(store.dispose);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 700);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              locale: Locale(language),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: dishcraveTheme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const DishcraveSettings(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(DishcraveSettings)),
        );
        Finder row(String title) => find.ancestor(
          of: find.text(title),
          matching: find.byType(ListTile),
        );
        final account = tester.getRect(row(l.editProfile));
        final prefs = tester.getRect(find.text(l.preferences));
        expect(prefs.top - account.bottom, greaterThanOrEqualTo(16));
        expect(
          tester.getRect(row(l.language)).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getCenter(find.byIcon(Icons.language)).dx,
          tester.getCenter(find.byIcon(Icons.contrast)).dx,
        );
        expect(find.text(l.settingsAdminTools), findsNothing);
        await tester.ensureVisible(row(l.language));
        await tester.tap(find.text(l.language));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
          find.text(language == 'ar' ? 'English' : 'العربية'),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(language == 'ar' ? 'العربية' : 'English'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        await tester.ensureVisible(row(l.appearance));
        await tester.tap(find.text(l.appearance));
        await tester.pumpAndSettle();
        expect(find.text(l.light), findsOneWidget);
        expect(find.text(l.dark), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(l.system),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        await tester.scrollUntilVisible(find.text(l.permissions), 150);
        expect(
          tester.getRect(find.text(l.privacy)).top -
              tester.getRect(row(l.notifications)).bottom,
          greaterThanOrEqualTo(16),
        );
        expect(tester.widget<ListTile>(row(l.privacyInfo)).trailing, isNull);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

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
