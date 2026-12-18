import 'package:flutter/material.dart';

/// Keeps full-page forms readable on tablets and clear of the home indicator.
/// The surrounding Scaffold already resizes its body for the keyboard.
class FormViewport extends StatelessWidget {
  const FormViewport({super.key, required this.child, this.bottom = true});

  final Widget child;
  final bool bottom;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: bottom,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: child,
      ),
    ),
  );
}
