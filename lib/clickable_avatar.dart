import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Circular, accessible feedback shared by every navigable avatar.
class ClickableAvatar extends StatefulWidget {
  const ClickableAvatar({
    super.key,
    required this.child,
    required this.onTap,
    required this.label,
  });
  final Widget child;
  final FutureOr<void> Function() onTap;
  final String label;
  @override
  State<ClickableAvatar> createState() => _ClickableAvatarState();
}

class _ClickableAvatarState extends State<ClickableAvatar> {
  bool pressed = false, opening = false;
  Future<void> handleTap() async {
    if (opening) return;
    setState(() => opening = true);
    if (!MediaQuery.disableAnimationsOf(context)) {
      unawaited(HapticFeedback.selectionClick());
    }
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      onTap: handleTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Material(
          type: MaterialType.transparency,
          child: InkResponse(
            excludeFromSemantics: true,
            onTap: opening ? null : handleTap,
            onHighlightChanged: (v) {
              if (mounted) setState(() => pressed = v);
            },
            customBorder: const CircleBorder(),
            containedInkWell: true,
            highlightShape: BoxShape.circle,
            splashColor: const Color(0xFF055052).withValues(alpha: .14),
            highlightColor: const Color(0xFF055052).withValues(alpha: .12),
            child: AnimatedScale(
              scale: pressed && !reduce ? 0.96 : 1.0,
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 130),
              curve: Curves.easeOut,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
