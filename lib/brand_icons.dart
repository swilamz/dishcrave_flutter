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
  }) : _inheritForeground = false;

  /// Use inside filled or disabled controls whose foreground conveys state.
  const BrandIcon.foreground(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
    this.textDirection,
  }) : _inheritForeground = true;
  final bool _inheritForeground;
  final IconData? icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;
  final TextDirection? textDirection;
  @override
  Widget build(BuildContext context) {
    return Icon(
      icon,
      size: size,
      // Brand glyphs stay teal even inside neutral Material icon themes.
      // Explicit colors and control foregrounds preserve contrast and state.
      color:
          color ??
          (_inheritForeground ? IconTheme.of(context).color : brandTeal),
      semanticLabel: semanticLabel,
      textDirection: textDirection,
    );
  }
}
