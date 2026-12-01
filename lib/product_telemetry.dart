import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ProductEvent {
  measurementStarted('measurement_started'),
  onboardingStarted('onboarding_started'),
  onboardingCompleted('onboarding_completed'),
  onboardingSkipped('onboarding_skipped'),
  authCompleted('auth_completed'),
  exploreOpened('explore_opened'),
  restaurantSearch('restaurant_search'),
  searchResultsShown('restaurant_search_results'),
  searchEmpty('restaurant_search_empty'),
  restaurantOpened('restaurant_opened'),
  restaurantReturned('restaurant_returned'),
  menuViewed('restaurant_menu_viewed'),
  restaurantSaved('restaurant_saved'),
  restaurantUnsaved('restaurant_unsaved'),
  mapMarkerSelected('map_marker_selected'),
  directionsOpened('restaurant_directions_opened'),
  reviewOpened('restaurant_review_opened'),
  reviewPublished('restaurant_review_published'),
  restaurantFollowed('restaurant_followed'),
  collectionOpened('restaurant_collection_opened'),
  correctionSubmitted('restaurant_correction_submitted'),
  sessionError('session_error');

  const ProductEvent(this.key);
  final String key;
}

enum DiagnosticKind { framework, platform, sessionRestore }

abstract interface class TelemetryProvider {
  Future<void> setUsageEnabled(bool value);
  Future<void> setDiagnosticsEnabled(bool value);
  Future<void> event(ProductEvent event);
  Future<void> failure(
    DiagnosticKind kind,
    StackTrace trace, {
    required bool fatal,
  });
}

class FirebaseTelemetryProvider implements TelemetryProvider {
  @override
  Future<void> setUsageEnabled(bool value) async {
    final analytics = FirebaseAnalytics.instance;
    if (!value) await analytics.setAnalyticsCollectionEnabled(false);
    await analytics.setConsent(
      analyticsStorageConsentGranted: value,
      adStorageConsentGranted: false,
      adUserDataConsentGranted: false,
      adPersonalizationSignalsConsentGranted: false,
    );
    if (value) {
      await analytics.setAnalyticsCollectionEnabled(true);
    } else {
      await analytics.resetAnalyticsData();
    }
  }

  @override
  Future<void> setDiagnosticsEnabled(bool value) async {
    final crashlytics = FirebaseCrashlytics.instance;
    // Remove reports accumulated before opt-in as well as after opt-out.
    if (!crashlytics.isCrashlyticsCollectionEnabled) {
      await crashlytics.deleteUnsentReports();
    }
    await crashlytics.setCrashlyticsCollectionEnabled(value);
    if (!value) await crashlytics.deleteUnsentReports();
  }

  @override
  Future<void> event(ProductEvent event) =>
      FirebaseAnalytics.instance.logEvent(name: event.key);

  @override
  Future<void> failure(
    DiagnosticKind kind,
    StackTrace trace, {
    required bool fatal,
  }) => FirebaseCrashlytics.instance.recordError(
    kind.name,
    trace,
    fatal: fatal,
    printDetails: false,
  );
}

/// Usage events have an explicit schema with no caller-supplied parameters.
/// Preferences are device-wide. Restaurant revisit history remains local.
class ProductTelemetry extends ChangeNotifier {
  ProductTelemetry({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final instance = ProductTelemetry();

  static const _usageKey = 'privacy.productUsage';
  static const _diagnosticsKey = 'privacy.crashDiagnostics';
  static const _firstKey = 'privacy.measurementStarted';
  static const _historyKey = 'privacy.restaurantVisitDays';
  static final _restaurantId = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final _safeFrame = RegExp(
    r'^#\d+\s+[\w.<>\$ ]+ \((?:package:dishcrave_flutter/|package:flutter/|dart:)[\w/.:_-]+\)$',
  );
  final DateTime Function() _now;
  TelemetryProvider? _provider;
  SharedPreferences? _preferences;
  bool _usage = false, _diagnostics = false, _changing = false;
  bool get available => _provider != null;
  bool get usage => _usage;
  bool get diagnostics => _diagnostics;
  bool get changing => _changing;

  Future<void> initialize(
    TelemetryProvider provider,
    SharedPreferences preferences,
  ) async {
    _provider = provider;
    _preferences = preferences;
    await setConsent(
      usage: preferences.getBool(_usageKey) ?? false,
      diagnostics: preferences.getBool(_diagnosticsKey) ?? false,
    );
  }

  Future<void> setConsent({bool? usage, bool? diagnostics}) async {
    final provider = _provider, prefs = _preferences;
    if (provider == null || prefs == null || _changing) return;
    _changing = true;
    if (usage == false) _usage = false;
    if (diagnostics == false) _diagnostics = false;
    notifyListeners();
    try {
      if (usage != null) {
        if (!usage) {
          await prefs.setBool(_usageKey, false);
          await prefs.remove(_historyKey);
          await prefs.remove(_firstKey);
        }
        await provider.setUsageEnabled(usage);
        _usage = usage;
        if (usage) {
          await prefs.setBool(_usageKey, true);
          if (prefs.getBool(_firstKey) != true) {
            try {
              await provider.event(ProductEvent.measurementStarted);
              await prefs.setBool(_firstKey, true);
            } catch (_) {
              // Retry the boundary event after the next app initialization.
            }
          }
        }
      }
    } finally {
      try {
        if (diagnostics != null) {
          if (!diagnostics) await prefs.setBool(_diagnosticsKey, false);
          await provider.setDiagnosticsEnabled(diagnostics);
          _diagnostics = diagnostics;
          if (diagnostics) await prefs.setBool(_diagnosticsKey, true);
        }
      } finally {
        _changing = false;
        notifyListeners();
      }
    }
  }

  void log(ProductEvent event) {
    if (_usage) unawaited(_provider!.event(event).catchError((_) {}));
  }

  void restaurantOpened(String id) {
    if (!_usage) return;
    log(ProductEvent.restaurantOpened);
    if (!_restaurantId.hasMatch(id)) return;
    final prefs = _preferences!;
    final day =
        _now().toUtc().millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final history = <String, int>{};
    for (final entry in prefs.getStringList(_historyKey) ?? const <String>[]) {
      final parts = entry.split(':');
      if (parts.length != 2 || !_restaurantId.hasMatch(parts.first)) continue;
      final previousDay = int.tryParse(parts.last);
      if (previousDay != null &&
          previousDay >= day - 30 &&
          previousDay <= day) {
        history[parts.first] = previousDay;
      }
    }
    final last = history.remove(id);
    if (last == day) return;
    if (last != null) log(ProductEvent.restaurantReturned);
    history[id] = day;
    unawaited(
      prefs
          .setStringList(
            _historyKey,
            history.entries
                .map((entry) => '${entry.key}:${entry.value}')
                .toList()
                .reversed
                .take(50)
                .toList()
                .reversed
                .toList(),
          )
          .catchError((_) => false),
    );
  }

  void diagnostic(
    DiagnosticKind kind,
    StackTrace? stack, {
    bool fatal = false,
  }) {
    if (!_diagnostics) return;
    final frames = stack
        ?.toString()
        .split('\n')
        .where(_safeFrame.hasMatch)
        .take(30);
    final trace = StackTrace.fromString(frames?.join('\n') ?? '');
    unawaited(_provider!.failure(kind, trace, fatal: fatal).catchError((_) {}));
  }

  void captureUnhandledErrors() {
    final previousFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      previousFlutter?.call(details);
      diagnostic(DiagnosticKind.framework, details.stack);
    };
    final dispatcher = PlatformDispatcher.instance;
    final previousPlatform = dispatcher.onError;
    dispatcher.onError = (error, stack) {
      diagnostic(DiagnosticKind.platform, stack, fatal: true);
      return previousPlatform?.call(error, stack) ?? false;
    };
  }
}
