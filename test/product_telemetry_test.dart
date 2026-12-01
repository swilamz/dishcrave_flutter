import 'package:dishcrave_flutter/product_telemetry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Provider implements TelemetryProvider {
  final events = <ProductEvent>[];
  final diagnostics = <(DiagnosticKind, String, bool)>[];
  bool usage = false, crashes = false, failRevocation = false;

  @override
  Future<void> setUsageEnabled(bool value) async {
    if (!value && failRevocation) throw StateError('Unavailable');
    usage = value;
  }

  @override
  Future<void> setDiagnosticsEnabled(bool value) async => crashes = value;

  @override
  Future<void> event(ProductEvent event) async {
    expect(usage, isTrue);
    events.add(event);
  }

  @override
  Future<void> failure(
    DiagnosticKind kind,
    StackTrace trace, {
    required bool fatal,
  }) async {
    expect(crashes, isTrue);
    diagnostics.add((kind, trace.toString(), fatal));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late _Provider provider;
  late ProductTelemetry telemetry;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    provider = _Provider();
    now = DateTime.utc(2026, 11, 20);
    telemetry = ProductTelemetry(now: () => now);
    addTearDown(telemetry.dispose);
    await telemetry.initialize(provider, prefs);
  });

  test(
    'both collectors require consent, which persists independently',
    () async {
      telemetry.log(ProductEvent.exploreOpened);
      telemetry.diagnostic(DiagnosticKind.platform, StackTrace.empty);
      expect(provider.events, isEmpty);
      expect(provider.diagnostics, isEmpty);

      await telemetry.setConsent(usage: true);
      expect(telemetry.diagnostics, isFalse);
      telemetry.log(ProductEvent.exploreOpened);
      expect(provider.events, [
        ProductEvent.measurementStarted,
        ProductEvent.exploreOpened,
      ]);

      final restarted = ProductTelemetry();
      final afterRestart = _Provider();
      addTearDown(restarted.dispose);
      await restarted.initialize(afterRestart, prefs);
      expect(restarted.usage, isTrue);
      expect(restarted.diagnostics, isFalse);
      expect(afterRestart.events, isEmpty);

      provider.failRevocation = true;
      await expectLater(telemetry.setConsent(usage: false), throwsStateError);
      expect(telemetry.usage, isFalse);
      telemetry.log(ProductEvent.restaurantSaved);
      expect(provider.events, hasLength(2));
      expect(prefs.getBool('privacy.productUsage'), isFalse);
    },
  );

  test(
    'return to a restaurant counts on another day and opt-out clears visits',
    () async {
      await telemetry.setConsent(usage: true);
      telemetry.restaurantOpened('example-branch');
      telemetry.restaurantOpened('example-branch');
      now = now.add(const Duration(days: 1));
      telemetry.restaurantOpened('example-branch');
      expect(
        provider.events.where((e) => e == ProductEvent.restaurantReturned),
        hasLength(1),
      );
      expect(prefs.getStringList('privacy.restaurantVisitDays'), isNotEmpty);
      await telemetry.setConsent(usage: false);
      expect(prefs.getStringList('privacy.restaurantVisitDays'), isNull);
      await telemetry.setConsent(usage: true);
      now = now.add(const Duration(days: 1));
      telemetry.restaurantOpened('example-branch');
      expect(
        provider.events.where((e) => e == ProductEvent.restaurantReturned),
        hasLength(1),
      );
    },
  );

  test(
    'diagnostic payload keeps app frames and discards uncontrolled information',
    () async {
      await telemetry.setConsent(diagnostics: true);
      telemetry.diagnostic(
        DiagnosticKind.platform,
        StackTrace.fromString(
          '#0      loadSession (package:dishcrave_flutter/main.dart:19:2)\n'
          '#1      private (https://example.test/path?token=test)\n'
          'Someone signed in as user@example.test\n'
          '#2      read (dart:async/zone.dart:22:1)',
        ),
        fatal: true,
      );
      expect(provider.events, isEmpty);
      expect(provider.diagnostics.single.$1, DiagnosticKind.platform);
      expect(provider.diagnostics.single.$2.split('\n'), [
        '#0      loadSession (package:dishcrave_flutter/main.dart:19:2)',
        '#2      read (dart:async/zone.dart:22:1)',
      ]);
      expect(provider.diagnostics.single.$3, isTrue);
      await telemetry.setConsent(diagnostics: false);
      telemetry.diagnostic(DiagnosticKind.framework, StackTrace.empty);
      expect(provider.diagnostics, hasLength(1));
    },
  );
}
