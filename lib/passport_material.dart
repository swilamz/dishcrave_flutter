import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'data.dart';

const foil = Color(0xffd8b76e);
const paper = Color(0xfff7f1dd);
const plum = Color(0xff563952);
const stampColors = [teal, Color(0xffac4225), olive, plum];
const binding = BorderRadiusDirectional.horizontal(
  start: Radius.circular(6),
  end: Radius.circular(20),
);

TextStyle engraving(
  BuildContext context, {
  double size = 12,
  Color color = teal,
  double spacing = 1.2,
  bool serif = false,
}) {
  final ar = Directionality.of(context) == TextDirection.rtl;
  return TextStyle(
    fontSize: size,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: color,
    fontFamily: serif && !ar ? 'Georgia' : null,
    letterSpacing: ar ? 0 : spacing,
  );
}

void dashed(
  Canvas canvas,
  Path path,
  Paint pen, {
  double dash = 4,
  double gap = 3,
}) {
  for (final m in path.computeMetrics()) {
    for (double i = 0; i < m.length; i += dash + gap) {
      canvas.drawPath(m.extractPath(i, i + dash), pen);
    }
  }
}

// Tile a small, deterministic weave instead of drawing thousands of fibers
// on each frame of a turn. The owning page releases its tile on disposal.
class BookSurface extends StatefulWidget {
  const BookSurface({super.key, required this.leather, required this.child});
  final bool leather;
  final Widget child;
  @override
  State<BookSurface> createState() => _BookSurfaceState();
}

class _BookSurfaceState extends State<BookSurface> {
  late ui.Image tile;
  late ui.ImageShader grain;
  void _weave() {
    const w = 96.0, h = 96.0;
    final leather = widget.leather;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    final rand = math.Random(47);
    for (final c in [Colors.white, ink]) {
      final marks = <Offset>[];
      for (int i = 0; i < w * h / (leather ? 11 : 46); i++) {
        final a = Offset(rand.nextDouble() * w, rand.nextDouble() * h);
        marks
          ..add(a)
          ..add(
            a +
                Offset(
                  rand.nextDouble() * (leather ? 1.6 : 4),
                  rand.nextDouble() * 2 - 1,
                ),
          );
      }
      canvas.drawPoints(
        ui.PointMode.lines,
        marks,
        Paint()
          ..strokeWidth = .75
          ..color = c.withValues(alpha: leather ? .095 : .055),
      );
    }

    final picture = recorder.endRecording();
    tile = picture.toImageSync(192, 192);
    picture.dispose();
    grain = ui.ImageShader(
      tile,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(.5, .5, 1).storage,
    );
  }

  @override
  void initState() {
    super.initState();
    _weave();
  }

  void _release() {
    grain.dispose();
    tile.dispose();
  }

  @override
  void didUpdateWidget(BookSurface old) {
    super.didUpdateWidget(old);
    if (old.leather != widget.leather) {
      _release();
      _weave();
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SurfacePainter(
      widget.leather,
      Directionality.of(context) == TextDirection.rtl,
      grain,
    ),
    child: widget.child,
  );
}

class _SurfacePainter extends CustomPainter {
  const _SurfacePainter(this.leather, this.rtl, this.grain);
  final ui.ImageShader grain;
  final bool leather, rtl;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.save();
    final w = s.width, h = s.height, rect = Offset.zero & s;
    if (rtl) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final base = Paint()
      ..shader =
          (leather
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xff0c6561), teal, Color(0xff043e42), ink],
                    )
                  : const LinearGradient(
                      colors: [Color(0xffe4dac1), paper, cream, paper],
                      stops: [0, .12, .72, 1],
                    ))
              .createShader(rect);
    canvas.drawRect(rect, base);
    canvas.drawRect(rect, Paint()..shader = grain);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = (leather ? foil : teal).withValues(alpha: leather ? .56 : .33);
    final edge = Rect.fromLTRB(leather ? 24 : 16, 12, w - 12, h - 12);
    dashed(
      canvas,
      Path()
        ..addRRect(RRect.fromRectAndRadius(edge, const Radius.circular(10))),
      stroke,
    );
    if (leather) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(edge.deflate(5), const Radius.circular(7)),
        stroke..color = foil.withValues(alpha: .2),
      );
    } else {
      canvas.save();
      canvas.translate(w * .51, h * .49);
      stroke
        ..strokeWidth = .6
        ..color = teal.withValues(alpha: .059);
      for (int i = 0; i < 58; i++) {
        canvas.rotate(math.pi / 29);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: w * .86, height: w * .46),
          stroke,
        );
      }
      canvas.restore();
    }
    final gutter = Rect.fromLTWH(0, 0, leather ? 24 : 32, h);
    canvas.drawRect(
      gutter,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.black.withValues(alpha: .25),
            Colors.white.withValues(alpha: .09),
            Colors.black.withValues(alpha: leather ? .36 : .09),
            Colors.transparent,
          ],
          stops: leather ? [0, .39, .62, 1] : [0, .12, .22, 1],
        ).createShader(gutter),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SurfacePainter old) =>
      old.grain != grain || old.leather != leather || old.rtl != rtl;
}

class FoilSeal extends CustomPainter {
  const FoilSeal({this.chip = false});
  final bool chip;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = foil
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final c = s.center(Offset.zero);
    if (chip) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(3)),
        p,
      );
      canvas.drawCircle(c, 5, p);
      canvas.drawLine(Offset(0, c.dy), c - const Offset(5, 0), p);
      canvas.drawLine(c + const Offset(5, 0), Offset(s.width, c.dy), p);
      return;
    }
    canvas.translate(c.dx, c.dy);
    final r = s.shortestSide / 2;
    for (final f in [1, .955, .68]) {
      canvas.drawCircle(Offset.zero, r * f, p..strokeWidth = f == 1 ? 1.6 : .8);
    }
    for (int i = 0; i < 48; i++) {
      canvas.rotate(math.pi / 24);
      canvas.drawLine(
        Offset(0, r * .89),
        Offset(0, r * (i % 4 == 0 ? .74 : .83)),
        p..strokeWidth = i % 4 == 0 ? 2 : 1,
      );
    }
    final globe = Rect.fromCenter(
      center: Offset.zero,
      width: r * .62,
      height: r * 1.32,
    );
    canvas.drawOval(globe, p..strokeWidth = 1.25);
    for (final f in [-.32, 0, .32]) {
      canvas.drawLine(Offset(-r * .39, f * r), Offset(r * .39, f * r), p);
    }
    // Fork and spoon frame the meridians.
    for (final sign in [-1, 1]) {
      final x = sign * r * .49;
      canvas.drawLine(
        Offset(x, -r * .14),
        Offset(x, r * .36),
        p..strokeWidth = 2.3,
      );
      if (sign == 1) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(x, -r * .22),
            width: r * .16,
            height: r * .28,
          ),
          p..style = PaintingStyle.fill,
        );
      } else {
        for (final dx in [-.08, 0, .08]) {
          canvas.drawLine(
            Offset(x + dx * r, -r * .36),
            Offset(x + dx * r, -r * .12),
            p..strokeWidth = 1.6,
          );
        }
        canvas.drawLine(
          Offset(x - r * .08, -r * .12),
          Offset(x + r * .08, -r * .12),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(FoilSeal old) => old.chip != chip;
}

enum Die { round, rectangle, oval, octagon, perforation }

class InkDie extends CustomPainter {
  const InkDie(this.shape, this.color);
  final Die shape;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(2);
    final pen = Paint()
      ..color = color.withValues(alpha: .83)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1;
    Path outline(Rect r) {
      if (shape == Die.round || shape == Die.oval) return Path()..addOval(r);
      if (shape == Die.octagon) {
        final x = r.width * .22, y = r.height * .22;
        return Path()..addPolygon([
          r.topLeft + Offset(x, 0),
          r.topRight - Offset(x, 0),
          r.topRight + Offset(0, y),
          r.bottomRight - Offset(0, y),
          r.bottomRight - Offset(x, 0),
          r.bottomLeft + Offset(x, 0),
          r.bottomLeft - Offset(0, y),
          r.topLeft + Offset(0, y),
        ], true);
      }
      return Path()
        ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)));
    }

    final edge = outline(rect);
    if (shape == Die.perforation) {
      dashed(canvas, edge, pen..strokeWidth = 3, dash: 3, gap: 2);
    } else {
      canvas.drawPath(edge, pen);
    }
    canvas.drawPath(outline(rect.deflate(4)), pen..strokeWidth = .9);
    dashed(
      canvas,
      edge,
      pen
        ..color = paper.withValues(alpha: .54)
        ..strokeWidth = 2.6,
      dash: .75,
      gap: 6.8,
    );
    canvas.drawPath(edge, Paint()..color = color.withValues(alpha: .035));
  }

  @override
  bool shouldRepaint(InkDie old) => shape != old.shape || color != old.color;
}
