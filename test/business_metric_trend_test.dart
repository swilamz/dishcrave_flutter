import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_dashboard_repository.dart';
import 'package:dishcrave_flutter/business_metric_trend.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('daily analytics use real current and previous windows and zero-fill absent event days', () {
    final metrics = BusinessMetrics.fromDays(
      [
        {'day': '2026-11-02', 'views': 9, 'saves': 2, 'directions': 4},
        {'day': '2026-11-09', 'views': 2, 'saves': 1},
        {'day': '2026-11-15', 'views': 1, 'directions': 2},
        {'day': '2026-11-16', 'views': 999}, // Outside selected period.
        {'day': '2026-11-01', 'views': 999}, // Outside previous period.
        {'day': 'invalid', 'views': 999},
      ],
      DateTime.utc(2026, 11, 9),
      7,
    );
    final views = metrics.series('views');
    expect(views.current, 3);
    expect(views.previous, 9);
    expect(views.daily, [2, 0, 0, 0, 0, 0, 1]);
    expect(views.direction, -1);
    expect(views.changeRatio, closeTo(-2 / 3, .0001));
    expect(metrics.series('saves').current, 1);
    expect(metrics.series('directions').previous, 4);
  });
  test('zero baseline never reports an infinite or fabricated percentage', () {
    const newActivity = BusinessMetricSeries(current: 3, previous: 0);
    const none = BusinessMetricSeries(current: 0, previous: 0);
    expect(newActivity.changeRatio, isNull);
    expect(newActivity.direction, 1);
    expect(none.changeRatio, isNull);
    expect(none.direction, 0);
    expect(const BusinessMetricSeries(current: 0, previous: 3).changeRatio, -1);
  });
  for (final brightness in Brightness.values) {
    for (final language in ['en', 'ar']) {
      testWidgets(
        'trend arrows, accessible colors and sparklines $brightness $language',
        (tester) async {
          for (final counts in [(15, 10), (5, 10), (10, 10), (3, 0), (0, 0)]) {
            final series = BusinessMetricSeries(
              current: counts.$1,
              previous: counts.$2,
              daily: [0, 2, 1, 3, 2, 4, counts.$1],
            );
            await tester.pumpWidget(
              MaterialApp(
                locale: Locale(language),
                theme: dishcraveTheme(brightness),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 150,
                      child: BusinessMetricTrend(series),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final context = tester.element(find.byType(BusinessMetricTrend)),
                l = AppLocalizations.of(
                  tester.element(find.byType(BusinessMetricTrend)),
                );
            final icon = series.direction > 0
                ? Icons.arrow_upward_rounded
                : series.direction < 0
                ? Icons.arrow_downward_rounded
                : Icons.remove;
            final color = tester.widget<Icon>(find.byIcon(icon)).color!;
            if (series.direction < 0) {
              expect(color, Theme.of(context).colorScheme.error);
            }
            if (series.direction > 0) {
              expect(color, isNot(Theme.of(context).colorScheme.error));
            }
            final background = Theme.of(context).colorScheme.surfaceContainer
                    .computeLuminance(),
                foreground = color.computeLuminance();
            expect(
              (foreground + .05) / (background + .05) > 4.5 ||
                  (background + .05) / (foreground + .05) > 4.5,
              isTrue,
            );
            if (series.direction == 0) {
              expect(find.text(l.bdNoChange), findsOneWidget);
            }
            if (series.previous == 0 && series.current > 0) {
              expect(find.text(l.bdNewActivity), findsOneWidget);
            }
            expect(
              find.byWidgetPredicate(
                (w) => w is CustomPaint && w.painter is BusinessSparkline,
              ),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
