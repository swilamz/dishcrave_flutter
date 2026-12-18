import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/entry.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_ux_matrix_test.dart' show host, viewport, openPhone;
import 'dishcrave_flow_test.dart' show FakeAuth;

void main() {
  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets('onboarding badges and final action fit $locale', (
      tester,
    ) async {
      viewport(tester, const Size(320, 568));
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: host(
            OnboardingScreen(onBrowse: () {}),
            locale: locale,
            textScale: 1.5,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(OnboardingScreen)),
      );
      for (final badge in [
        l.discoverBadge,
        l.shareBadge,
        l.connectBadge,
        l.exploreBadge,
      ]) {
        final box = tester.getRect(find.text(badge));
        expect(box.left, greaterThanOrEqualTo(36));
        expect(box.right, lessThanOrEqualTo(284));
        if (badge != l.exploreBadge) {
          await tester.tap(find.text(l.continueButton));
          await tester.pumpAndSettle();
        }
      }
      expect(find.text(l.findMyTable), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    for (final width in [320.0, 390.0, 768.0]) {
      testWidgets('price bands fit scaled text and align $locale $width', (
        tester,
      ) async {
        viewport(tester, Size(width, 680));
        await tester.pumpWidget(
          host(
            Scaffold(
              body: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                children: [PriceBands(selected: 1, onSelect: (_) {})],
              ),
            ),
            locale: locale,
            textScale: width == 390 ? 1 : 1.5,
            brightness: locale.languageCode == 'ar'
                ? Brightness.dark
                : Brightness.light,
          ),
        );
        expect(tester.takeException(), isNull);
        final tiles = find.descendant(
          of: find.byType(PriceBands),
          matching: find.byType(InkWell),
        );
        expect(tiles, findsNWidgets(priceBands.length));
        final bounds = List.generate(
          priceBands.length,
          (i) => tester.getRect(tiles.at(i)),
        );
        expect(
          bounds.map((b) => b.left).reduce((a, b) => a < b ? a : b),
          closeTo(26, 0.1),
        );
        expect(
          bounds.map((b) => b.right).reduce((a, b) => a > b ? a : b),
          closeTo(width - 26, 0.1),
        );
        expect(bounds.first.height, bounds[1].height);
      });
    }
    testWidgets('phone country control stays aligned on validation $locale', (
      tester,
    ) async {
      viewport(tester, const Size(320, 568));
      await tester.pumpWidget(
        host(
          AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {}),
          locale: locale,
          textScale: 1.35,
        ),
      );
      await openPhone(tester);
      final l = AppLocalizations.of(
        tester.element(find.byType(AuthScreen).last),
      );
      final country = find.byKey(const ValueKey('phone-country'));
      final codeHeight = tester.getSize(country).height;
      final send = find.text(l.ui69);
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text(l.option62), findsOneWidget);
      expect(tester.getSize(country).height, closeTo(codeHeight, 1));
      expect(tester.takeException(), isNull);
    });
  }
}
