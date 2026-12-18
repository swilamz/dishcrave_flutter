import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'dish_plate_icon.dart';
import 'l10n/app_localizations.dart';

/// Compact activity feedback for lists, forms and uploads.
class InlineLoading extends StatefulWidget {
  const InlineLoading({
    super.key,
    this.semanticsLabel,
    this.value,
    this.compact = false,
  });

  final String? semanticsLabel;
  final double? value;
  final bool compact;

  @override
  State<InlineLoading> createState() => _InlineLoadingState();
}

class _InlineLoadingState extends State<InlineLoading>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.brightness == Brightness.dark
        ? Color.lerp(scheme.primary, Colors.white, .55)!
        : scheme.primary;
    final progress = widget.value?.clamp(0.0, 1.0);
    return Semantics(
      label:
          widget.semanticsLabel ?? AppLocalizations.of(context).loadingContent,
      value: progress == null ? null : '${(progress * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox(
        height: widget.compact ? 12 : 36,
        child: Center(
          widthFactor: 1,
          child: RepaintBoundary(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: widget.compact ? 2 : 6,
                  children: [for (var i = 0; i < 3; i++) _plate(i, color)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _plate(int index, Color color) {
    final phase = (_pulse.value - index * .15) % 1;
    final lift = _still
        ? 0.0
        : math.pow(math.sin(math.pi * phase), 6).toDouble();
    return Transform.translate(
      offset: Offset(0, -(widget.compact ? 1 : 3) * lift),
      child: DishPlateIcon(
        size: widget.compact ? 12 : 21,
        color: color.withValues(alpha: _still ? 1 : .55 + .45 * lift),
      ),
    );
  }
}
