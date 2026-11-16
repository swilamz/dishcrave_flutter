import 'package:flutter/material.dart';

import 'brand_icons.dart';

/// A compact fork beside a plate, drawn as one brand glyph in either direction.
class DishPlateIcon extends StatelessWidget {
  const DishPlateIcon({super.key, this.size = 28, this.color});
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _PlatePainter(color ?? brandTeal)),
    ),
  );
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(const Offset(15.2, 12), 7.4, stroke);
    canvas.drawCircle(const Offset(15.2, 12), 5.2, stroke..strokeWidth = 1.2);
    stroke.strokeWidth = 1.6;
    canvas.drawPath(
      Path()
        ..moveTo(1.5, 3)
        ..lineTo(1.5, 7)
        ..quadraticBezierTo(1.5, 9, 3.2, 9)
        ..quadraticBezierTo(4.9, 9, 4.9, 7)
        ..lineTo(4.9, 3),
      stroke,
    );
    canvas.drawLine(const Offset(3.2, 3), const Offset(3.2, 21), stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlatePainter oldDelegate) => oldDelegate.color != color;
}
