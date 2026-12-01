import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/product_telemetry.dart';
import 'package:dishcrave_flutter/telemetry_settings.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Provider implements TelemetryProvider {
  Completer<void>? pendingUsage;
  bool usage = false, diagnostics = false;

  @override
  Future<void> setUsageEnabled(bool value) async {
    await pendingUsage?.future;
    usage = value;
  }

  @override
  Future<void> setDiagnosticsEnabled(bool value) async => diagnostics = value;

  @override
  Future<void> event(ProductEvent event) async {}

  @override
  Future<void> failure(
    DiagnosticKind kind,
    StackTrace trace, {
    required bool fatal,
  }) async {}
}

void main() {
  for (final language in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets('Material telemetry consent on iOS $language $brightness', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          'privacy.productUsage': false,
          'privacy.crashDiagnostics': true,
        });
        final prefs = await SharedPreferences.getInstance();
        final provider = _Provider();
        final telemetry = ProductTelemetry();
        addTearDown(telemetry.dispose);
        await telemetry.initialize(provider, prefs);

        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            theme: dishcraveTheme(brightness)
                .copyWith(platform: TargetPlatform.iOS),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Scaffold(body: TelemetrySettingsLink(telemetry: telemetry)),
          ),
        );
        await tester.tap(find.byType(ListTile));
        await tester.pumpAndSettle();

        final tiles = find.byType(SwitchListTile);
        expect(tiles, findsNWidgets(2));
        expect(find.byType(Switch), findsNWidgets(2));
        expect(find.byType(CupertinoSwitch), findsNothing);
        final usage = tiles.at(0), diagnostics = tiles.at(1);
        expect(
          Directionality.of(tester.element(usage)),
          language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(Theme.of(tester.element(usage)).brightness, brightness);
        expect(tester.widget<SwitchListTile>(usage).value, isFalse);
        expect(tester.widget<SwitchListTile>(diagnostics).value, isTrue);

        provider.pendingUsage = Completer<void>();
        await tester.ensureVisible(usage);
        await tester.tap(usage);
        await tester.pump();
        expect(telemetry.changing, isTrue);
        expect(tester.widget<SwitchListTile>(usage).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(diagnostics).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(usage).value, isFalse);

        provider.pendingUsage!.complete();
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(usage).value, isTrue);
        expect(tester.widget<SwitchListTile>(usage).onChanged, isNotNull);
        expect(provider.usage, isTrue);
        expect(prefs.getBool('privacy.productUsage'), isTrue);

        await tester.ensureVisible(diagnostics);
        await tester.tap(diagnostics);
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(diagnostics).value, isFalse);
        expect(provider.diagnostics, isFalse);
        expect(prefs.getBool('privacy.crashDiagnostics'), isFalse);
        expect(prefs.getBool('privacy.productUsage'), isTrue);

        final restarted = ProductTelemetry();
        addTearDown(restarted.dispose);
        await restarted.initialize(_Provider(), prefs);
        expect(restarted.usage, isTrue);
        expect(restarted.diagnostics, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
