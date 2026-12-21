import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:share_plus/share_plus.dart';

import 'passport_material.dart';
import 'widgets.dart';
import 'data.dart';
import 'food_passport.dart';
import 'l10n/app_localizations.dart';

String amountEGP(AppLocalizations l, int cents) =>
    '${(cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2)} ${l.msCurrency}';
String venueTitle(AppLocalizations l, Venue v) =>
    l.localeName.startsWith('ar') && v.arabicName.isNotEmpty
    ? v.arabicName
    : v.name;

String printedDate(AppLocalizations l, DateTime? date) => date == null
    ? l.passportUnknown
    : DateFormat('dd MMM yy', l.localeName).format(date);

class PassportJacket extends StatefulWidget {
  const PassportJacket(this.handle, {super.key});
  final String handle;
  @override
  State<PassportJacket> createState() => _JacketState();
}

class _JacketState extends State<PassportJacket>
    with SingleTickerProviderStateMixin {
  late final shimmer = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      shimmer.stop();
      shimmer.value = .42;
    } else if (!shimmer.isAnimating) {
      shimmer.repeat();
    }
  }

  @override
  void dispose() {
    shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: BookSurface(
              leather: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(36, 32, 24, 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Flexible(
                      flex: 2,
                      child: Image.asset(
                        'assets/dishcrave-logo.png',
                        width: 144,
                        excludeFromSemantics: true,
                        color: foil,
                        cacheWidth: 480,
                      ),
                    ),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          l.passportTitle.toUpperCase(),
                          style: engraving(
                            context,
                            size: 25,
                            color: foil,
                            spacing: 3,
                            serif: true,
                          ),
                        ),
                      ),
                    ),
                    const Flexible(
                      flex: 6,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: CustomPaint(painter: FoilSeal()),
                      ),
                    ),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.handle,
                          textDirection: widget.handle.startsWith('@')
                              ? TextDirection.ltr
                              : null,
                          style: engraving(
                            context,
                            size: 17,
                            color: foil,
                            spacing: .4,
                          ),
                        ),
                      ),
                    ),
                    const Flexible(
                      child: CustomPaint(
                        size: Size(32, 20),
                        painter: FoilSeal(chip: true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: CustomPaint(painter: _Sheen(shimmer), willChange: true),
          ),
        ],
      ),
    );
  }
}

class _Sheen extends CustomPainter {
  _Sheen(this.light) : super(repaint: light);
  final Animation<double> light;
  @override
  void paint(Canvas canvas, Size size) {
    final x = light.value * 5 - 2.5;
    if (x.abs() > 1.9) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(x - .55, -.12),
          end: Alignment(x + .55, .12),
          colors: const [
            Colors.transparent,
            Color(0x1afff3dc),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Sheen old) => old.light != light;
}

class IdentityLeaf extends StatelessWidget {
  const IdentityLeaf(
    this.book,
    this.name,
    this.handle,
    this.photo,
    this.uid,
    this.issued, {
    super.key,
  });
  final FoodPassport book;
  final String name, handle, photo, uid;
  final DateTime issued;
  String get serial {
    var n = 17;
    for (final c in uid.codeUnits) {
      n = (n * 31 + c) % 1679616;
    }
    return 'DC-${n.toRadixString(36).toUpperCase().padLeft(4, "0")}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final best = FoodPassport.ranked(
      book.areas.map((key, v) => MapEntry(key, v.length)),
    ).firstOrNull;
    final code = handle
        .replaceAll('@', '')
        .toUpperCase()
        .replaceAll(RegExp('[^A-Z0-9]'), '<');
    Widget field(String label, String value, {bool latin = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          label.toUpperCase(),
          style: engraving(context, size: 12, spacing: .6, color: olive),
        ),
        Text(
          value,
          textDirection: latin ? TextDirection.ltr : null,
          style: engraving(context, size: 16, color: ink, spacing: 0),
        ),
      ],
    );
    final photoBox = CustomPaint(
      painter: const InkDie(Die.perforation, olive),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Avatar(name, size: 76, photo: photo),
            const PositionedDirectional(
              end: -8,
              bottom: -8,
              child: DecoratedBox(
                decoration: BoxDecoration(color: teal, shape: BoxShape.circle),
                child: Padding(
                  padding: EdgeInsets.all(4),
                  child: CustomPaint(
                    size: Size.square(24),
                    painter: FoilSeal(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        field(l.passportHolder, name),
        if (handle.isNotEmpty)
          Text(
            handle,
            textDirection: TextDirection.ltr,
            style: engraving(context, spacing: 0, size: 14),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        LayoutBuilder(
          builder: (_, box) =>
              box.maxWidth < 222 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [photoBox, details],
                )
              : Row(
                  spacing: 16,
                  children: [
                    photoBox,
                    Expanded(child: details),
                  ],
                ),
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0x305e8e85),
                Color(0x30bfa7cb),
                Color(0x335aada8),
                Color(0x20a5482c),
              ],
            ),
          ),
          child: Text(
            '✦   ${l.passportBadge.toUpperCase()}   ✦',
            textAlign: TextAlign.center,
            style: engraving(context, spacing: 1),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 12,
          children: [
            field(l.passportNumber, serial, latin: true),
            field(l.passportIssued, printedDate(l, issued)),
          ],
        ),
        Row(
          children: [
            Expanded(child: field(l.passportHome, best ?? '—')),
            const SizedBox(width: 8),
            Transform.rotate(
              angle: -.1,
              child: CustomPaint(
                painter: const InkDie(Die.rectangle, teal),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Text(
                        book.stamps.length.toString().padLeft(2, '0'),
                        style: engraving(context, size: 19),
                      ),
                      SizedBox(
                        width: 60,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l.passportStamps,
                            style: engraving(context, spacing: 0),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.all(8),
            color: teal.withValues(alpha: .075),
            child: FittedBox(
              child: Text(
                [
                  'P<DISHCRAVE<<$code',
                  '${serial.replaceAll('-', '')}<<${DateFormat('yyMMdd', 'en').format(issued)}<<<DC',
                ].map((s) => s.padRight(30, '<').substring(0, 30)).join('\n'),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  letterSpacing: 1,
                  height: 1.45,
                  color: ink,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ExplorationVisas extends StatelessWidget {
  const ExplorationVisas(this.book, {super.key});
  final FoodPassport book;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final counts = book.areas.map((k, v) => MapEntry(k, v.length));
    final cuisines = FoodPassport.ranked(book.cuisines);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          l.passportDistricts,
          style: engraving(context, size: 16, spacing: 0),
        ),
        if (counts.isEmpty) Text(l.passportNoArea),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, key) in FoodPassport.ranked(counts).indexed)
              CustomPaint(
                painter: InkDie(Die.perforation, stampColors[i % 4]),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_outlined,
                        color: stampColors[i % 4],
                        size: 24,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$key · ${counts[key]}',
                        style: engraving(
                          context,
                          color: stampColors[i % 4],
                          spacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const Divider(height: 8),
        Text(
          l.passportFavorites,
          style: engraving(context, size: 16, spacing: 0),
        ),
        if (cuisines.isEmpty) Text(l.passportNoCuisine),
        for (final key in cuisines)
          Container(
            decoration: BoxDecoration(
              color: olive.withValues(alpha: .09),
              border: Border.all(color: olive.withValues(alpha: .3)),
              borderRadius: BorderRadiusDirectional.horizontal(
                start: Radius.circular(20),
                end: Radius.circular(4),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.radio_button_unchecked,
                  size: 12,
                  color: olive,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        key,
                        style: engraving(
                          context,
                          spacing: 0,
                          size: 14,
                          color: ink,
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor:
                            book.cuisines[key]! /
                            book.cuisines[cuisines.first]!,
                        child: const ColoredBox(
                          color: olive,
                          child: SizedBox(height: 4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text('${book.cuisines[key]}', style: engraving(context)),
              ],
            ),
          ),
      ],
    );
  }
}

class MonthlyRecap extends StatefulWidget {
  const MonthlyRecap(this.book, {super.key});
  final FoodPassport book;
  @override
  State<MonthlyRecap> createState() => _MonthlyRecapState();
}

class _MonthlyRecapState extends State<MonthlyRecap> {
  final target = GlobalKey();
  int index = 0;
  bool busy = false;
  Future<void> share() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final boundary =
          target.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final rect = boundary.localToGlobal(Offset.zero) & boundary.size;
      final image = await boundary.toImage(
        pixelRatio: 1080 / boundary.size.width,
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png'),
          ],
          fileNameOverrides: ['Dishcrave.png'],
          sharePositionOrigin: rect,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).passportFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), months = widget.book.months;
    if (months.isEmpty) return Text(l.passportNoMonth);
    final month = months[index.clamp(0, months.length - 1)],
        b = widget.book.during(month);
    final loc = MaterialLocalizations.of(context);
    final title = DateFormat(
      'MMM · yy',
      l.localeName,
    ).format(month).toUpperCase();
    final best = b.stamps[FoodPassport.ranked(b.frequency).first]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (months.length > 1)
          DropdownButtonFormField<DateTime>(
            initialValue: month,
            isExpanded: true,
            items: [
              for (final m in months)
                DropdownMenuItem(value: m, child: Text(loc.formatMonthYear(m))),
            ],
            onChanged: (m) => setState(() => index = months.indexOf(m!)),
          ),
        RepaintBoundary(
          key: target,
          child: ColoredBox(
            color: paper,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    color: teal,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Image.asset(
                        'assets/dishcrave-logo.png',
                        width: 96,
                        color: cream,
                        excludeFromSemantics: true,
                      ),
                      Text(
                        title,
                        style: engraving(
                          context,
                          size: 16,
                          spacing: 0,
                          color: cream,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  color: cream,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.passportMonth.toUpperCase(),
                        style: engraving(context, color: olive),
                      ),
                      for (final pair in [
                        (l.passportTop, venueTitle(l, best.venue)),
                        (l.passportDishes, '${b.dishes.length}'),
                        if (b.cuisines.isNotEmpty)
                          (
                            l.passportBest,
                            FoodPassport.ranked(b.cuisines).first,
                          ),
                        (l.passportNew, '${widget.book.unlocked(month)}'),
                        if (b.spent != null)
                          (l.passportSpent, amountEGP(l, b.spent!)),
                      ]) ...[
                        const Divider(height: 16, color: Color(0x405e6b4a)),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              pair.$1,
                              style: engraving(context, size: 13, spacing: 0),
                            ),
                            Text(
                              pair.$2,
                              style: engraving(
                                context,
                                size: 15,
                                color: ink,
                                spacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const CustomPaint(
                  painter: _Perforation(),
                  child: SizedBox(height: 48),
                ),
                Container(
                  height: 12,
                  decoration: const BoxDecoration(
                    color: olive,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: busy ? null : share,
          icon: const Icon(Icons.ios_share),
          label: Text(l.passportPostcard),
        ),
      ],
    );
  }
}

class _Perforation extends CustomPainter {
  const _Perforation();
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = cream);
    for (final x in [0.0, s.width]) {
      c.drawCircle(Offset(x, 0), 8, Paint()..color = paper);
    }
    dashed(
      c,
      Path()
        ..moveTo(8, 0)
        ..lineTo(s.width - 8, 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = olive,
    );
    // Decorative, non-scannable bars on the ticket stub.
    for (int i = 0; i < 50; i++) {
      final dx = s.width * .14 + i * s.width * .014;
      c.drawLine(
        Offset(dx, 12),
        Offset(dx, 36),
        Paint()
          ..color = ink
          ..strokeWidth = [1.0, 2.0, 1.0, 1.5, 2.0, 1.0, 1.0][i % 7],
      );
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => false;
}
