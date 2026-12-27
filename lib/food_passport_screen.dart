import 'account_device_writes.dart' show writeAccountData;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:shared_preferences/shared_preferences.dart';

import 'brand_icons.dart';
import 'business.dart';
import 'data.dart';
import 'discovery.dart';
import 'food_passport.dart';
import 'inline_loading.dart';
import 'l10n/app_localizations.dart';
import 'passport_cards.dart';
import 'passport_material.dart';
import 'passport_stamp.dart';
import 'restaurant_listing_photo.dart';
import 'restaurant_map_data.dart';
import 'restaurant_map_surface.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_picker.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';

class PassportLink extends StatelessWidget {
  const PassportLink({super.key});
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: const BrandIcon(Icons.book_outlined),
        title: Text(l.passportTitle),
        subtitle: Text(l.passportHint),
        trailing: const BrandIcon(Icons.arrow_forward_rounded, size: 20),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const FoodPassportScreen()),
        ),
      ),
    );
  }
}

class FoodPassportScreen extends StatefulWidget {
  const FoodPassportScreen({super.key});
  @override
  State<FoodPassportScreen> createState() => _FoodPassportScreenState();
}

class _FoodPassportScreenState extends State<FoodPassportScreen> {
  late final store = SocialScope.read(context);
  late final uid = store.profileUserId;
  late final session = store.accountSessionVersion;
  int request = 0;
  final awaitingHistory = FoodPassport([]);
  FoodPassport? journal;
  bool offline = false;
  DateTime issued = DateTime.now();
  AppLocalizations get l => AppLocalizations.of(context);
  bool get current =>
      mounted &&
      store.accountSessionVersion == session &&
      store.profileUserId == uid;
  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final ticket = ++request;
    if (uid == null) return;
    var manual = <PassportEntry>[];
    var history = PassportHistory();
    var failed = false;
    try {
      manual = await store.passportBook.read(uid!);
      final prefs = await SharedPreferences.getInstance();
      final key = 'passport.issued.$uid';
      issued = DateTime.tryParse(prefs.getString(key) ?? '') ?? issued;
      if (!prefs.containsKey(key)) {
        await writeAccountData(uid!, () async {
          await prefs.setString(key, issued.toIso8601String());
        });
      }
      if (!current) return;
      history = await store.passportHistory(uid!);
    } catch (_) {
      failed = true;
    }
    if (!current || ticket != request) return;
    setState(() {
      offline = failed;
      journal = history.journal(uid!, manual);
    });
  }

  Future<void> choose() async {
    final venue = store.remotePosts != null
        ? await pickRestaurant(context)
        : await showModalBottomSheet<Venue>(
            context: context,
            useSafeArea: true,
            builder: (_) => RestaurantPicker(
              source: Stream.value(restaurants.map(demoVenue).toList()),
            ),
          );
    if (!mounted || !current || venue == null) return;
    if (await stampVisit(context, venue) && current) {
      await refresh();
    }
  }

  Future<void> open(Venue venue) async {
    if (venue.values['demoId'] case final int id) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              RestaurantDiscovery(restaurants.firstWhere((r) => r.id == id)),
        ),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RestaurantBusinessProfile(id: venue.id),
        ),
      );
    }
    if (current) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    SocialScope.of(context);
    if (!current || uid == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l.profileUnavailable)),
      );
    }
    final b = journal;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.passportTitle),
        actions: [
          IconButton(
            tooltip: MaterialLocalizations.of(context)
                .refreshIndicatorSemanticLabel,
            onPressed: b == null ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: PassportPages(
              loading: b == null,
              book: b ?? awaitingHistory,
              name: store.name,
              uid: uid!,
              photo: store.avatar,
              issued: issued,
              handle: store.handle.isEmpty ? '' : '@${store.handle}',
              open: open,
              log: choose,
              onRefresh: refresh,
              offline: offline,
            ),
          ),
        ),
      ),
    );
  }
}

enum PassportPage { id, stamps, dishes, areas, map, recap }

class PassportPages extends StatefulWidget {
  const PassportPages({
    super.key,
    required this.book,
    required this.name,
    required this.log,
    required this.open,
    required this.onRefresh,
    this.initial,
    this.offline = false,
    this.loading = false,
    this.handle = '',
    this.uid = '',
    this.photo = '',
    this.issued,
  });
  final FoodPassport book;
  final String name, handle, uid, photo;
  final DateTime? issued;
  final VoidCallback log;
  final ValueChanged<Venue> open;
  final Future<void> Function() onRefresh;
  final PassportPage? initial;
  final bool offline, loading;
  @override
  State<PassportPages> createState() => _PassportPagesState();
}

class _PassportPagesState extends State<PassportPages>
    with SingleTickerProviderStateMixin {
  late final AnimationController hinge;
  late final PageController pages;
  late int index;
  bool get snap => MediaQuery.disableAnimationsOf(context);
  List<PassportPage> get sections => _pages(widget.book);
  List<PassportPage> _pages(FoodPassport book) => [
    PassportPage.id,
    ...List.filled(
      math.max(1, (book.stamps.length + 3) ~/ 4),
      PassportPage.stamps,
    ),
    ...List.filled(
      math.max(1, (book.dishes.length + 4) ~/ 5),
      PassportPage.dishes,
    ),
    PassportPage.areas,
    PassportPage.map,
    PassportPage.recap,
  ];
  @override
  void initState() {
    super.initState();
    index = sections.indexOf(widget.initial ?? PassportPage.id);
    pages = PageController(initialPage: index, keepPage: false);
    hinge = AnimationController(
      vsync: this,
      value: widget.initial == null ? 0 : 1,
      duration: const Duration(milliseconds: 490),
    );
  }

  @override
  void didUpdateWidget(PassportPages old) {
    super.didUpdateWidget(old);
    if (widget.book != old.book) {
      final previous = _pages(old.book);
      final type = previous[index];
      final relative = index - previous.indexOf(type);
      final next = math.min(
        sections.indexOf(type) + relative,
        sections.lastIndexOf(type),
      );
      if (next != index) {
        index = next;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && pages.hasClients) pages.jumpToPage(index);
        });
      }
    }
  }

  @override
  void dispose() {
    hinge.dispose();
    pages.dispose();
    super.dispose();
  }

  void flip(bool open) {
    if (hinge.isAnimating) return;
    if (open) {
      final initial = sections.indexOf(widget.initial ?? PassportPage.id);
      if (index != initial && pages.hasClients) pages.jumpToPage(initial);
      index = initial;
    }
    if (snap) {
      hinge.value = open ? 1 : 0;
    } else if (open) {
      hinge.forward();
    } else {
      hinge.reverse();
    }
  }

  void turn(int target) {
    if (!pages.hasClients || target == index) return;
    if (snap) {
      pages.jumpToPage(target);
    } else {
      pages.animateToPage(
        target,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        rtl = Directionality.of(context) == TextDirection.rtl;
    final labels = [
      l.passportIdentity,
      l.passportStamps,
      l.passportManifest,
      l.passportVisas,
      l.passportAtlas,
      l.passportPass,
    ];
    final types = sections;
    final sign = rtl ? -1.0 : 1.0;
    final pin = rtl ? Alignment.centerRight : Alignment.centerLeft;
    final b = widget.book;
    Widget content(PassportPage type, int offset) => switch (type) {
      PassportPage.id => IdentityLeaf(
        b,
        widget.name,
        widget.handle,
        widget.photo,
        widget.uid.isEmpty ? widget.name : widget.uid,
        widget.issued ?? DateTime.now(),
      ),
      PassportPage.stamps => _Visas(b, offset, widget.log, widget.open),
      PassportPage.dishes => _Manifest(b, offset, widget.open),
      PassportPage.areas => ExplorationVisas(b),
      PassportPage.map => _PassportMap(b, widget.open),
      PassportPage.recap => MonthlyRecap(b),
    };
    final body = PageView.builder(
      // Warm the first visa page, without prefetching map tiles.
      allowImplicitScrolling: index == 0,
      scrollCacheExtent: index == 0
          ? const ScrollCacheExtent.viewport(.01)
          : null,
      controller: pages,
      itemCount: types.length,
      onPageChanged: (n) => setState(() => index = n),
      physics: snap
          ? const NeverScrollableScrollPhysics()
          : const PageScrollPhysics(),
      itemBuilder: (context, i) {
        final type = types[i], offset = i - types.indexOf(type);
        return AnimatedBuilder(
          animation: pages,
          child: RepaintBoundary(
            child: _Leaf(i, labels[type.index], type, content(type, offset)),
          ),
          builder: (_, child) {
            final d =
                (pages.hasClients && pages.position.hasContentDimensions
                        ? (pages.page ?? index.toDouble()) - i
                        : 0.0)
                    .clamp(-1.0, 1.0);
            final depth = d.abs();
            return Transform(
              alignment: d >= 0 ? pin : -pin,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .00095)
                ..rotateY(-sign * d * .49)
                ..scaleByDouble(1, 1 - .045 * depth, 1, 1),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  if (depth > .001)
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: pin,
                            end: -pin,
                            colors: [
                              Colors.transparent,
                              ink.withValues(alpha: .36 * depth),
                              Colors.transparent,
                            ],
                            stops: [0, .5 + d * .45, 1],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
    final table = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xff202525)
        : cream;
    final jacket = PassportJacket(
      widget.handle.isEmpty ? widget.name : widget.handle,
    );
    final printed = Theme(
      data: _paperTheme,
      child: DefaultTextStyle(
        style: const TextStyle(color: ink, fontSize: 14, height: 1.35),
        child: GestureDetector(
          onHorizontalDragEnd: snap
              ? (d) {
                  final velocity = (d.primaryVelocity ?? 0) * sign;
                  if (velocity == 0) return;
                  turn(
                    (index + (velocity < 0 ? 1 : -1)).clamp(
                      0,
                      types.length - 1,
                    ),
                  );
                }
              : null,
          child: body,
        ),
      ),
    );
    return ColoredBox(
      color: table,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = math.min(416.0, box.maxWidth - 64);
          final height = math.max(
            392.0,
            math.min(box.maxHeight - 96, width * 1.57),
          );
          final book = AnimatedBuilder(
            animation: hinge,
            child: widget.loading
                ? const ColoredBox(
                    color: paper,
                    child: Center(child: InlineLoading()),
                  )
                : printed,
            builder: (context, leaf) {
              final t = Curves.easeInOutCubic.transform(hinge.value);
              final opened = hinge.isCompleted;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: width + 48,
                    height: height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (!widget.loading)
                          PositionedDirectional(
                            end: 0,
                            top: 24,
                            bottom: 24,
                            width: 48,
                            child: Offstage(
                              offstage: !opened,
                              child: _Ribbons(
                                types[index],
                                labels,
                                (v) => turn(types.indexOf(v)),
                              ),
                            ),
                          ),
                        // A stable key keeps the PageView attached while the ribbons appear.
                        PositionedDirectional(
                          key: const ValueKey('bound-book'),
                          start: 0,
                          top: 0,
                          bottom: 0,
                          width: width,
                          child: Transform.translate(
                            offset: Offset(sign * 24 * (1 - t), 0),
                            child: _Binding(
                              t,
                              pin,
                              sign,
                              jacket,
                              leaf!,
                              () => flip(true),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: width + 32,
                    child: opened
                        ? widget.loading
                              ? IconButton(
                                  tooltip: l.passportClose,
                                  onPressed: () => flip(false),
                                  icon: const Icon(Icons.menu_book_outlined),
                                )
                              : _controls(context, types.length)
                        : TextButton.icon(
                            onPressed: () => flip(true),
                            label: Text(l.passportOpen),
                            icon: const Icon(
                              Icons.touch_app_outlined,
                              size: 20,
                            ),
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
              );
            },
          );
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.offline)
                      TextButton(
                        onPressed: widget.onRefresh,
                        child: Text('${l.passportOffline}  ${l.retry}'),
                      ),
                    const SizedBox(height: 16),
                    book,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static final _paperTheme = ThemeData.light().copyWith(
    colorScheme: ColorScheme.fromSeed(seedColor: teal)
        .copyWith(primary: teal, onSurface: ink),
    scaffoldBackgroundColor: paper,
  );

  Widget _controls(BuildContext context, int total) {
    final l = AppLocalizations.of(context),
        material = MaterialLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          tooltip: l.passportClose,
          onPressed: () => flip(false),
          icon: const Icon(Icons.menu_book_outlined),
        ),
        IconButton(
          tooltip: material.previousPageTooltip,
          onPressed: index == 0 ? null : () => turn(index - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Flexible(
          child: FittedBox(
            child: Text(
              '${index + 1} / $total',
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        IconButton(
          tooltip: material.nextPageTooltip,
          onPressed: index == total - 1 ? null : () => turn(index + 1),
          icon: const Icon(Icons.chevron_right),
        ),
        if (widget.book.stamps.isEmpty &&
            sections[index] == PassportPage.stamps)
          const SizedBox.square(dimension: 48)
        else
          IconButton(
            tooltip: l.passportLog,
            onPressed: widget.log,
            icon: const Icon(Icons.add_location_alt_outlined),
          ),
      ],
    );
  }
}

class _Binding extends StatelessWidget {
  const _Binding(
    this.t,
    this.pin,
    this.sign,
    this.jacket,
    this.leaf,
    this.open,
  );
  final double t, sign;
  final Alignment pin;
  final Widget jacket, leaf;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: teal,
        borderRadius: binding,
        boxShadow: [
          BoxShadow(
            color: ink.withValues(alpha: .24),
            offset: Offset(sign * 4, 12),
            blurRadius: 24,
          ),
          const BoxShadow(
            color: Color(0x4008242B),
            offset: Offset(0, 3),
            blurRadius: 5,
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (int n = 0; n < 3; n++)
            PositionedDirectional(
              start: 4,
              top: 4 - n.toDouble(),
              bottom: 4 - n.toDouble(),
              end: 2 + n * 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: binding,
                  color: n == 1 ? const Color(0xffbfb6a1) : paper,
                  border: Border.all(color: const Color(0xffc9c0a7)),
                ),
              ),
            ),
          // Lay out the ID under the jacket before the first tap.
          Offstage(
            offstage: t == 0,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(6, 2, 8, 2),
              child: ClipRRect(
                borderRadius: binding,
                child: IgnorePointer(ignoring: t < 1, child: leaf),
              ),
            ),
          ),
          if (t < 1)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: pin,
                    end: -pin,
                    colors: [
                      Colors.black.withValues(alpha: .5 * (1 - t)),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          if (t < 1)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Transform(
                alignment: pin,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .001)
                  ..rotateY(sign * t * math.pi * .98),
                child: ClipRRect(
                  borderRadius: binding,
                  child: t < .51
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            jacket,
                            ColoredBox(
                              color: Colors.black.withValues(alpha: t * .7),
                            ),
                          ],
                        )
                      : const ColoredBox(color: teal),
                ),
              ),
            ),
          if (t == 0)
            Semantics(
              button: true,
              label: AppLocalizations.of(context).passportOpen,
              child: GestureDetector(
                key: const ValueKey('passport-cover'),
                behavior: HitTestBehavior.opaque,
                onTap: open,
                onHorizontalDragEnd: (_) => open(),
              ),
            ),
        ],
      ),
    );
  }
}

class _Ribbons extends StatelessWidget {
  const _Ribbons(this.current, this.labels, this.select);
  final PassportPage current;
  final List<String> labels;
  final ValueChanged<PassportPage> select;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (final p in PassportPage.values)
        Semantics(
          selected: p == current,
          child: Material(
            color: stampColors[p.index % 4],
            borderRadius: const BorderRadiusDirectional.horizontal(
              end: Radius.circular(8),
            ),
            child: IconButton(
              key: ValueKey(p),
              tooltip: labels[p.index],
              onPressed: () => select(p),
              padding: EdgeInsets.zero,
              color: cream,
              icon: Icon(
                [
                  Icons.badge_outlined,
                  Icons.approval_outlined,
                  Icons.restaurant_menu,
                  Icons.explore_outlined,
                  Icons.map_outlined,
                  Icons.confirmation_number_outlined,
                ][p.index],
                size: p == current ? 24 : 19,
              ),
              style: IconButton.styleFrom(
                side: p == current
                    ? const BorderSide(color: cream, width: 2)
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Leaf extends StatelessWidget {
  const _Leaf(this.number, this.label, this.type, this.content);
  final int number;
  final String label;
  final PassportPage type;
  final Widget content;
  @override
  Widget build(BuildContext context) => BookSurface(
    leather: false,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(28, 24, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: PageStorageKey(number),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label.toUpperCase(),
                          style: engraving(context, size: 18, serif: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        type == PassportPage.map
                            ? Icons.explore_outlined
                            : Icons.public,
                        size: 24,
                        color: teal,
                      ),
                    ],
                  ),
                  const Divider(height: 24, color: olive),
                  content,
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Text(
              (number + 1).toString().padLeft(2, '0'),
              style: engraving(context, color: olive),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Visas extends StatelessWidget {
  const _Visas(this.book, this.offset, this.log, this.open);
  final FoodPassport book;
  final int offset;
  final VoidCallback log;
  final ValueChanged<Venue> open;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (book.stamps.isEmpty) {
      return Column(
        spacing: 16,
        children: [
          CustomPaint(
            painter: const _Vacant(),
            child: SizedBox.square(
              dimension: 160,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 115,
                      child: Text(
                        l.passportFirst,
                        style: engraving(
                          context,
                          size: 15,
                          spacing: 0,
                          color: olive,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Text(l.passportIntro, textAlign: TextAlign.center),
          FilledButton(
            onPressed: log,
            child: Text(l.passportFirstAction, textAlign: TextAlign.center),
          ),
        ],
      );
    }
    final entries = book.stamps.values.skip(offset * 4).take(4).toList();
    return LayoutBuilder(
      builder: (context, c) {
        final single =
            c.maxWidth < 228 || MediaQuery.textScalerOf(context).scale(14) > 18;
        final size = single
            ? math.min(c.maxWidth - 8, 204.0)
            : (c.maxWidth - 12) / 2;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 24,
            children: [
              for (final (i, e) in entries.indexed)
                Padding(
                  padding: EdgeInsets.only(top: [0.0, 20.0, 16.0, 0.0][i]),
                  child: SizedBox.square(
                    dimension: size,
                    child: _PressStamp(e, i, book, open),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Vacant extends CustomPainter {
  const _Vacant();
  @override
  void paint(Canvas canvas, Size size) => dashed(
    canvas,
    Path()..addOval((Offset.zero & size).deflate(2)),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = olive.withValues(alpha: .48)
      ..strokeWidth = 2,
    dash: 6,
    gap: 5,
  );
  @override
  bool shouldRepaint(_Vacant old) => false;
}

class _PressStamp extends StatefulWidget {
  const _PressStamp(this.entry, this.i, this.book, this.open);
  final PassportEntry entry;
  final int i;
  final FoodPassport book;
  final ValueChanged<Venue> open;
  @override
  State<_PressStamp> createState() => _PressStampState();
}

class _PressStampState extends State<_PressStamp> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final dishes = widget.book.dishes
        .where((v) => v.venue.id == e.venue.id)
        .toList();
    return Semantics(
      button: true,
      child: GestureDetector(
        key: ValueKey('inspect-${e.venue.id}'),
        onTapDown: (_) => setState(() => pressed = true),
        onTapCancel: () => setState(() => pressed = false),
        onTap: () async {
          setState(() => pressed = false);
          final result = await showModalBottomSheet<bool>(
            context: context,
            backgroundColor: Colors.transparent,
            useSafeArea: true,
            isScrollControlled: true,
            sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
                ? AnimationStyle.noAnimation
                : null,
            builder: (context) => _Stub(e, dishes),
          );
          if (result == true && mounted) widget.open(e.venue);
        },
        child: AnimatedScale(
          scale: pressed ? .93 : 1,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 90),
          child: StampImprint(e, widget.i, dishes.length),
        ),
      ),
    );
  }
}

Widget _photo(BuildContext context, Venue v) {
  final photo = restaurantListingPhotos[v.id], demo = v.values['demoId'];
  if (demo is int) return FoodImage(restaurantPhoto(demo));
  if (v.cover.isNotEmpty) {
    return restaurantImage(context, v.cover, BoxFit.cover, 600);
  }
  if (photo != null) return RestaurantListingCover(photo: photo);
  return const ColoredBox(
    color: paper,
    child: Center(child: Icon(Icons.storefront_outlined, color: teal)),
  );
}

class _Stub extends StatelessWidget {
  const _Stub(this.entry, this.dishes);
  final PassportEntry entry;
  final List<PassportEntry> dishes;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cream,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 20)],
          ),
          child: DefaultTextStyle(
            style: const TextStyle(color: ink, fontSize: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                AspectRatio(
                  aspectRatio: 1.65,
                  child: _photo(context, entry.venue),
                ),
                Text(
                  venueTitle(l, entry.venue),
                  style: engraving(context, size: 22, serif: true),
                ),
                Text(
                  [
                    entry.district,
                    printedDate(l, entry.date),
                  ].where((s) => s.isNotEmpty).join('  ·  '),
                ),
                for (final d in dishes)
                  Text(
                    [
                      d.dish,
                      if (d.rating != null) '★ ${d.rating}/5',
                      if (d.cents != null) amountEGP(l, d.cents!),
                      if (d.date != entry.date) printedDate(l, d.date),
                    ].join('  ·  '),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: teal,
                    foregroundColor: cream,
                  ),
                  child: Text(l.passportInspect),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Manifest extends StatelessWidget {
  const _Manifest(this.book, this.offset, this.open);
  final FoodPassport book;
  final int offset;
  final ValueChanged<Venue> open;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (book.dishes.isEmpty) return Text(l.passportNoDish);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in book.dishes.skip(offset * 5).take(5))
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => open(e.venue),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        e.dish,
                        style: engraving(
                          context,
                          size: 16,
                          spacing: 0,
                          color: ink,
                          serif: true,
                        ),
                      ),
                      if (e.cents != null)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: rust),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              amountEGP(l, e.cents!),
                              style: engraving(
                                context,
                                color: stampColors[1],
                                spacing: 0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text(
                    venueTitle(l, e.venue),
                    style: engraving(context, size: 13, spacing: 0),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(
                        printedDate(l, e.date),
                        style: engraving(context, color: olive, spacing: 0),
                      ),
                      if (e.rating != null)
                        Text(
                          '★' * e.rating! + '☆' * (5 - e.rating!),
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: stampColors[1], fontSize: 14),
                        ),
                    ],
                  ),
                  const Divider(height: 16, color: Color(0x605e6b4a)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _PassportMap extends StatefulWidget {
  const _PassportMap(this.book, this.open);
  final FoodPassport book;
  final ValueChanged<Venue> open;
  @override
  State<_PassportMap> createState() => _PassportMapState();
}

class _PassportMapState extends State<_PassportMap> {
  String? selected;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final pins = filterRestaurantMap(
      widget.book.stamps.values.map((v) => v.venue).toList(),
      '',
      'All',
    ).pins;
    if (pins.isEmpty) return Text(l.passportNoPins);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: olive),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Stack(
              children: [
                RestaurantMapSurface(
                  passport: true,
                  pins: pins,
                  selected: selected,
                  onPin: (pin) {
                    setState(() => selected = pin.restaurants.first.id);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        Scrollable.ensureVisible(
                          context,
                          alignment: 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                        );
                      }
                    });
                  },
                  onDismiss: () => setState(() => selected = null),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        for (int i = 0; i < 3; i++)
                          Expanded(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0x1808242b),
                                    Colors.transparent,
                                    Color(0x30ffffff),
                                  ],
                                  stops: [0, .14, 1],
                                ),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final pin in pins.where((p) => p.contains(selected)))
          for (final v in pin.restaurants)
            TextButton(
              onPressed: () => widget.open(v),
              child: Row(
                spacing: 8,
                children: [
                  SizedBox.square(dimension: 48, child: _photo(context, v)),
                  Expanded(child: Text(venueTitle(l, v))),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
        Text(l.passportPins, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
