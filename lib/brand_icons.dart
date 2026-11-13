import 'package:flutter/material.dart';

const brandTeal = Color(0xFF055052);

/// Plain brand glyphs without extra surfaces or layout padding.
class BrandIcon extends StatelessWidget {
  const BrandIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
  });
  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveColor = color ?? IconTheme.of(context).color;
    final destructive = color == Colors.red || color == scheme.error;
    // Filled controls retain their contrasting foreground; standalone icons
    // share the exact same brand teal in both appearances, without decoration.
    final onFilled =
        effectiveColor == scheme.onPrimary || effectiveColor == Colors.white;
    return Icon(
      icon,
      size: size,
      color: destructive ? color : (onFilled ? effectiveColor : brandTeal),
      semanticLabel: semanticLabel,
      textDirection: textDirection,
    );
  }
}
