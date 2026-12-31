import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'passport_cards.dart';
import 'passport_material.dart';
import 'data.dart';
import 'brand_icons.dart';
import 'food_passport.dart';
import 'l10n/app_localizations.dart';
import 'restaurant_picker.dart';
import 'social_store.dart';

class StampAction extends StatelessWidget {
  const StampAction(this.venue, {super.key});
  final Venue venue;
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    if (s.profileUserId == null || s.isBusinessContext) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      onPressed: () => stampVisit(context, venue),
      icon: const BrandIcon(Icons.approval_outlined, size: 20),
      label: Text(AppLocalizations.of(context).passportStamp),
    );
  }
}

Future<bool> stampVisit(BuildContext context, Venue venue) async {
  final s = SocialScope.read(context),
      uid = s.profileUserId,
      session = s.accountSessionVersion;
  if (uid == null) return false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: paper,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null,
    builder: (_) => Theme(
      data: ThemeData.light().copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: teal)
            .copyWith(primary: teal),
      ),
      child: _StampForm(venue, s.remotePosts != null, (entry, sync) async {
        if (s.profileUserId != uid || s.accountSessionVersion != session) {
          throw StateError('session');
        }
        if (sync) {
          await CloudPassportSource(s.remotePosts!).stamp(uid, entry);
        } else {
          await s.passportBook.stamp(uid, entry);
        }
      }),
    ),
  );
  if (saved == true && context.mounted && s.accountSessionVersion == session) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).passportSaved)),
    );
    return true;
  }
  return false;
}

class _StampForm extends StatefulWidget {
  const _StampForm(this.venue, this.canSync, this.save);
  final bool canSync;
  final Venue venue;
  final Future<void> Function(PassportEntry, bool) save;
  @override
  State<_StampForm> createState() => _StampFormState();
}

class _StampFormState extends State<_StampForm> {
  final form = GlobalKey<FormState>(),
      dish = TextEditingController(),
      paid = TextEditingController();
  late final area = TextEditingController(text: passportDistrict(widget.venue)),
      cuisine = TextEditingController(
        text: widget.venue.cuisine.split(RegExp(r'[/·،,]')).first.trim(),
      );
  DateTime day = DateUtils.dateOnly(DateTime.now());
  int? rating;
  bool saving = false, failed = false, sync = false;
  PassportEntry? stamped;
  @override
  void dispose() {
    for (final c in [dish, paid, area, cuisine]) {
      c.dispose();
    }
    super.dispose();
  }

  String get amount => paid.text
      .trim()
      .replaceAll('٫', '.')
      .replaceAll(',', '.')
      .replaceAllMapped(
        RegExp('[٠-٩]'),
        (m) => (m[0]!.codeUnitAt(0) - 1632).toString(),
      );
  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      final entry = PassportEntry(
        widget.venue,
        day,
        dish: dish.text.trim(),
        area: area.text.trim(),
        cuisine: cuisine.text.trim(),
        rating: rating,
        cents: amount.isEmpty ? null : (double.parse(amount) * 100).round(),
      );
      FocusScope.of(context).unfocus();
      await widget.save(entry, sync);
      if (mounted) setState(() => stamped = entry);
    } catch (_) {
      if (mounted) {
        setState(() {
          failed = true;
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        items = restaurantItems(widget.venue);
    if (stamped case final entry?) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: StampSlam(
                entry,
                onDone: () {
                  if (mounted && ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.pop(context, true);
                  }
                },
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    const Icon(Icons.approval_outlined, color: teal),
                    Expanded(
                      child: Text(
                        l.passportEntry.toUpperCase(),
                        style: engraving(context),
                      ),
                    ),
                  ],
                ),
                Text(
                  venueTitle(l, widget.venue),
                  style: engraving(context, size: 22, serif: true),
                ),
                const Divider(color: olive, height: 4),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined),
                  onPressed: () async {
                    final next = await showDatePicker(
                      context: context,
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                      initialDate: day,
                    );
                    if (mounted && next != null) setState(() => day = next);
                  },
                  label: Text(
                    '${l.passportWhen} · ${MaterialLocalizations.of(context).formatMediumDate(day)}',
                  ),
                ),
                TextFormField(
                  controller: dish,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l.passportDish,
                    suffixIcon: items.isEmpty
                        ? null
                        : PopupMenuButton<String>(
                            tooltip: l.bizMenu,
                            onSelected: (v) => dish.text = v,
                            itemBuilder: (_) => [
                              for (final item in items)
                                PopupMenuItem(
                                  value: item.name,
                                  child: Text(item.name),
                                ),
                            ],
                          ),
                  ),
                ),
                for (final field in [
                  (area, l.passportArea),
                  (cuisine, l.passportCuisine),
                ])
                  TextFormField(
                    controller: field.$1,
                    decoration: InputDecoration(labelText: field.$2),
                    textInputAction: TextInputAction.next,
                  ),
                TextFormField(
                  controller: paid,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: l.passportPaid),
                  validator: (_) =>
                      amount.isEmpty ||
                          RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(amount)
                      ? null
                      : l.passportInvalid,
                ),
                Text(l.passportRate),
                Wrap(
                  spacing: 8,
                  children: [
                    for (int i = 1; i <= 5; i++)
                      IconButton(
                        tooltip: '$i / 5',
                        onPressed: () =>
                            setState(() => rating = rating == i ? null : i),
                        icon: Icon(
                          i <= (rating ?? 0) ? Icons.star : Icons.star_border,
                          color: Theme.of(context).colorScheme.tertiary,
                        ),
                      ),
                  ],
                ),
                if (widget.canSync)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.passportSync),
                    subtitle: Text(sync ? l.passportPrivate : l.passportLocal),
                    value: sync,
                    onChanged: saving
                        ? null
                        : (value) => setState(() => sync = value),
                  )
                else
                  Text(
                    l.passportLocal,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (failed) Text(l.passportError),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(l.passportStamp),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StampImprint extends StatelessWidget {
  const StampImprint(this.entry, this.index, this.count, {super.key});
  final PassportEntry entry;
  final int index, count;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        color = stampColors[index % 4],
        shape = Die.values[index % 4];
    final rounded = shape == Die.round || shape == Die.oval;
    Widget line(String value, double size, {bool bold = false}) => Text(
      value,
      textAlign: TextAlign.center,
      style: engraving(
        context,
        color: color,
        size: size,
        spacing: 0,
        serif: bold,
      ),
    );
    return RepaintBoundary(
      child: Transform.rotate(
        angle: const [-.15, .09, -.07, .14][index % 4],
        child: Center(
          child: AspectRatio(
            aspectRatio: shape == Die.rectangle
                ? 1.24
                : shape == Die.oval
                ? 1.18
                : 1,
            child: CustomPaint(
              painter: InkDie(shape, color),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: rounded ? 16 : 12,
                  vertical: 12,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 112,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 4),
                        Icon(
                          [
                            Icons.star,
                            Icons.restaurant,
                            Icons.local_cafe,
                            Icons.explore,
                          ][index % 4],
                          size: 14,
                          color: color,
                        ),
                        Text(
                          venueTitle(l, entry.venue),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: engraving(
                            context,
                            size: 17,
                            spacing: 0,
                            color: color,
                            serif: true,
                          ),
                        ),
                        if (entry.district.isNotEmpty)
                          Text(
                            entry.district,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: engraving(
                              context,
                              size: 13,
                              spacing: 0,
                              color: color,
                            ),
                          ),
                        Divider(
                          color: color,
                          height: 6,
                          indent: 8,
                          endIndent: 8,
                        ),
                        line(printedDate(l, entry.date).toUpperCase(), 14),
                        line('${l.passportDishes} · $count', 12),
                        const SizedBox(height: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StampSlam extends StatefulWidget {
  const StampSlam(this.entry, {required this.onDone, super.key});
  final PassportEntry entry;
  final VoidCallback onDone;
  @override
  State<StampSlam> createState() => _SlamState();
}

class _SlamState extends State<StampSlam> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 640),
  );
  bool hit = false;
  @override
  void initState() {
    super.initState();
    controller.addListener(() {
      if (!hit && controller.value >= .3) {
        hit = true;
        HapticFeedback.mediumImpact();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.value = 1;
      }
      controller.forward().then((_) {
        if (mounted) widget.onDone();
      });
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: SizedBox.square(
      dimension: 180,
      child: StampImprint(widget.entry, 0, widget.entry.dish.isEmpty ? 0 : 1),
    ),
    builder: (_, child) {
      final v = controller.value, after = ((v - .3) / .7).clamp(0.0, 1.0);
      final scale = v < .3
          ? 1.8 - .88 * Curves.easeIn.transform(v / .3)
          : .92 + .08 * Curves.elasticOut.transform(after);
      return Stack(
        alignment: Alignment.center,
        children: [
          if (v >= .3)
            Transform.scale(
              scale: 1 + after * .55,
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: teal.withValues(alpha: .35 * (1 - after)),
                    width: 3 * (1 - after),
                  ),
                ),
              ),
            ),
          Transform.rotate(
            angle: (1 - v) * .18,
            child: Transform.scale(scale: scale, child: child),
          ),
        ],
      );
    },
  );
}
