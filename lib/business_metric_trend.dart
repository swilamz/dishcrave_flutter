import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'business_dashboard_repository.dart';
import 'l10n/app_localizations.dart';

/// Comparison is activity volume, not revenue or a forecast. Color is always
/// paired with an arrow and text; zero baselines never produce infinite growth.
class BusinessMetricTrend extends StatelessWidget {
  const BusinessMetricTrend(this.series, {super.key});
  final BusinessMetricSeries series;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final direction = series.direction;
    final color = direction > 0
        ? (theme.brightness == Brightness.dark
              ? const Color(0xFF8BD49B)
              : const Color(0xFF276A39))
        : direction < 0
        ? theme.colorScheme.error
        : (theme.brightness == Brightness.dark
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.onSurface);
    final ratio = series.changeRatio;
    final percent = ratio == null
        ? ''
        : NumberFormat.percentPattern(l.localeName).format(ratio.abs());
    final label = direction == 0
        ? l.bdNoChange
        : ratio == null
        ? l.bdNewActivity
        : direction > 0
        ? l.bdTrendUp(percent)
        : l.bdTrendDown(percent);
    return Semantics(
      label: l.bdTrendSummary(
        NumberFormat.decimalPattern(l.localeName).format(series.current),
        NumberFormat.decimalPattern(l.localeName).format(series.previous),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                direction > 0
                    ? Icons.arrow_upward_rounded
                    : direction < 0
                    ? Icons.arrow_downward_rounded
                    : Icons.remove,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (series.daily.isNotEmpty) ...[
            const SizedBox(height: 10),
            Semantics(
              label: l.bdDailyTrend,
              value: l.bdDailySummary(
                series.daily.length,
                NumberFormat.decimalPattern(l.localeName)
                    .format(series.daily.reduce(math.min)),
                NumberFormat.decimalPattern(l.localeName)
                    .format(series.daily.reduce(math.max)),
              ),
              child: SizedBox(
                height: 28,
                width: double.infinity,
                child: CustomPaint(
                  painter: BusinessSparkline(series.daily, color),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class BusinessSparkline extends CustomPainter {
  const BusinessSparkline(this.values, this.color);
  final List<int> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final peak = values.fold<int>(0, math.max);
    final points = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          i * size.width / (values.length - 1),
          peak == 0
              ? size.height - 2
              : size.height - 2 - (values[i] / peak) * (size.height - 4),
        ),
    ];
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = color.withValues(alpha: .08));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(points.last, 2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(BusinessSparkline oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.values.length != values.length ||
      !List.generate(
        values.length,
        (i) => oldDelegate.values[i] == values[i],
      ).every((equal) => equal);
}
