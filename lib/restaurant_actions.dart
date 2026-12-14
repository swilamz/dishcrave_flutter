import 'package:flutter/material.dart';

/// Keep whole actions together. Each row shares its spare width in proportion to the labels.
class RestaurantActions extends StatelessWidget {
  const RestaurantActions({super.key, required this.children});
  final List<RestaurantAction> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final width = constraints.maxWidth;
      final rows = <Widget>[];
      final row = <Widget>[];
      var used = 0.0;
      for (final action in children) {
        final requiredWidth = action.preferredWidth(context);
        if (row.isNotEmpty && used + gap + requiredWidth > width) {
          rows.add(Row(spacing: gap, children: List.of(row)));
          row.clear();
          used = 0;
        }
        if (row.isNotEmpty) used += gap;
        used += requiredWidth;
        row.add(Expanded(flex: requiredWidth.ceil(), child: action));
      }
      if (row.isNotEmpty) rows.add(Row(spacing: gap, children: row));
      return Column(spacing: gap, children: rows);
    },
  );
}

class RestaurantAction extends StatelessWidget {
  const RestaurantAction({
    super.key,
    required this.label,
    this.icon,
    this.alternateLabel,
    required this.onPressed,
    this.primary = false,
    this.busy = false,
  });
  final String label;
  final String? alternateLabel;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary, busy;
  static const _padding = EdgeInsets.symmetric(horizontal: 10);
  static const _iconSize = 18.0;
  static const _iconGap = 6.0;

  // Reserve both states so toggling Follow or Save never moves Directions.
  double preferredWidth(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge!;
    final effectiveStyle = MediaQuery.boldTextOf(context)
        ? style.copyWith(fontWeight: FontWeight.bold)
        : style;
    final painter = TextPainter(
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      locale: Localizations.localeOf(context),
    );
    var textWidth = 0.0;
    for (final value in [label, ?alternateLabel]) {
      painter.text = TextSpan(text: value, style: effectiveStyle);
      painter.layout();
      if (painter.width > textWidth) textWidth = painter.width;
    }
    painter.dispose();
    final leading = icon != null || busy ? _iconSize + _iconGap : 0.0;
    return textWidth.ceilToDouble() + _padding.horizontal + leading;
  }

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            SizedBox(
              width: _iconSize,
              height: _iconSize,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: primary
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else if (icon != null)
            Icon(icon, size: _iconSize),
          if (busy || icon != null) const SizedBox(width: _iconGap),
          Flexible(
            child: label.contains(' ')
                ? Text(label, textAlign: TextAlign.center)
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1),
                  ),
          ),
        ],
      ),
    );
    final buttonStyle =
        (primary ? FilledButton.styleFrom : OutlinedButton.styleFrom)(
          textStyle: Theme.of(context).textTheme.labelLarge,
          minimumSize: const Size(44, 48),
          padding: _padding,
          foregroundColor: primary
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).brightness == Brightness.dark
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.primary,
          side: primary
              ? null
              : BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
    return primary
        ? FilledButton(style: buttonStyle, onPressed: onPressed, child: content)
        : OutlinedButton(
            style: buttonStyle,
            onPressed: onPressed,
            child: content,
          );
  }
}
