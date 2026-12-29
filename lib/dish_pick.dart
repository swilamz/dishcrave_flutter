import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'business_menu_widgets.dart';
import 'dish_pick_engine.dart';
import 'inline_loading.dart';
import 'l10n/app_localizations.dart';
import 'menu_item_detail.dart';
import 'remote_media_image.dart';
import 'restaurant_logo.dart';
import 'social_store.dart';

Color _accent(ColorScheme c) => c.brightness == Brightness.dark
    ? Color.lerp(c.primary, c.onPrimary, .64)!
    : c.primary;

/// Show only the first letter of the transparent Dishcrave wordmark.
/// Source coordinates stay left-aligned in both English and Arabic.
class _DishPickMark extends StatelessWidget {
  const _DishPickMark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    const letter = Rect.fromLTRB(64, 124, 424, 558);
    final scale = size / letter.height;
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: SizedBox(
          width: letter.width * scale,
          height: size,
          child: Stack(
            children: [
              Positioned(
                left: -letter.left * scale,
                top: -letter.top * scale,
                child: Image.asset(
                  'assets/dishcrave-logo.png',
                  width: 2158 * scale,
                  height: 729 * scale,
                  color: _accent(Theme.of(context).colorScheme),
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DishPickEntry extends StatelessWidget {
  const DishPickEntry({super.key});
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        t = Theme.of(context),
        c = t.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 350),
        builder: (_, v, child) => Transform.translate(
          offset: Offset(0, 5 * (1 - v)),
          child: Opacity(opacity: .65 + .35 * v, child: child),
        ),
        child: Material(
          color: c.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _accent(c).withValues(alpha: .25)),
          ),
          child: InkWell(
            onTap: () {
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DishPickScreen()),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const _DishPickMark(size: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.pickTitle,
                          style: t.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l.pickHint,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 22,
                    color: c.tertiary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Step { craving, filters, results, saved }

class DishPickScreen extends StatefulWidget {
  const DishPickScreen({super.key});
  @override
  State<DishPickScreen> createState() => _DishPickScreenState();
}

class _DishPickScreenState extends State<DishPickScreen> {
  late final store = SocialScope.read(context);
  late final uid = store.profileUserId;
  late final session = store.accountSessionVersion;
  late final media = store.remotePosts!.media;
  _Step step = _Step.craving, prior = _Step.craving;
  PickFilters filters = PickFilters();
  List<PickDish>? dishes;
  final _loaded = <String, PickDish>{};
  final _cursors = <String>{};
  String? _nextPage;
  bool _loading = false;
  List<PickDish> results = [];
  final busy = <String>{}, seen = <String>{};
  bool failed = false, locating = false;
  int rotation = 0;
  AppLocalizations get l => AppLocalizations.of(context);
  ColorScheme get colors => Theme.of(context).colorScheme;
  bool get current =>
      mounted &&
      store.accountSessionVersion == session &&
      store.profileUserId == uid;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    try {
      do {
        final path = Uri(
          path: '/v1/dish-pick',
          queryParameters: _nextPage == null ? null : {'after': _nextPage},
        );
        final data = await media.socialRequest(
          path.toString(),
          {},
          method: 'GET',
          expectedUid: uid,
          timeout: const Duration(seconds: 12),
        );
        if (!current) return;
        final page = PickDish.decode(data);
        final next = data['next'] as String?;
        if (next != null && !_cursors.add(next)) {
          throw const FormatException('Repeated DishPick cursor');
        }
        for (final dish in page) {
          _loaded[dish.key] = dish;
        }
        _nextPage = next;
      } while (_nextPage != null);
      dishes = _loaded.values.toList();
      _loaded.clear();
      _cursors.clear();
      if (step == _Step.results ||
          prior == _Step.results && step == _Step.saved) {
        select();
      }
      setState(() {});
    } catch (_) {
      if (current) setState(() => failed = true);
    } finally {
      _loading = false;
    }
  }

  void select({bool more = false}) {
    final now = DateTime.now();
    if (!more) {
      seen.clear();
    } else {
      final last = results.map((d) => d.key);
      seen.addAll(last);
      if (!dishes!.any(
        (d) => !seen.contains(d.key) && filters.accepts(d, now),
      )) {
        seen
          ..clear()
          ..addAll(last);
      }
    }
    results = pickDishes(
      dishes ?? [],
      filters,
      now: now,
      followed: store.followedRestaurants,
      neighborhoods: store.draft.neighborhoods,
      rotation: more ? ++rotation : rotation,
      previous: seen,
    );
  }

  void go(_Step next) {
    if (next == _Step.saved) prior = step;
    if (next == _Step.results && step != _Step.saved) select();
    setState(() => step = next);
  }

  void back() {
    if (step == _Step.craving) {
      Navigator.pop(context);
      return;
    }
    go(
      step == _Step.saved
          ? prior
          : step == _Step.results
          ? _Step.filters
          : _Step.craving,
    );
  }

  void message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  Future<void> near() async {
    if (!dishes!.any((d) => d.place.coordinates != null)) {
      message(l.pickNoGps);
      return;
    }
    setState(() => locating = true);
    try {
      if (await Geolocator.checkPermission() == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (current && step == _Step.filters) {
        filters.origin = LatLng(p.latitude, p.longitude);
        filters.area = null;
      }
    } catch (_) {
      if (current) message(l.pickGpsFail);
    } finally {
      if (current) setState(() => locating = false);
    }
  }

  Future<void> save(PickDish dish) async {
    if (!busy.add(dish.key)) return;
    setState(() {});
    try {
      final result = await media.socialRequest(
        '/v1/dish-pick/saved',
        {
          'restaurantId': dish.place.id,
          'itemId': dish.id,
          'saved': dish.item['saved'] != true,
        },
        method: 'PUT',
        expectedUid: uid,
      );
      if (current) dish.item['saved'] = result['saved'] as bool;
    } catch (_) {
      if (current) message(l.pickSaveError);
    } finally {
      if (current) setState(() => busy.remove(dish.key));
    }
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.4),
    ),
  );
  Widget grid(List<Widget> tiles) => LayoutBuilder(
    builder: (_, box) {
      final two =
          box.maxWidth >= 280 &&
          MediaQuery.textScalerOf(context).scale(14) < 20;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final tile in tiles)
            SizedBox(
              width: two ? (box.maxWidth - 10) / 2 : box.maxWidth,
              child: tile,
            ),
        ],
      );
    },
  );
  Widget option(
    String label,
    bool selected,
    VoidCallback tap, {
    IconData? icon,
  }) {
    final fg = selected ? colors.onPrimary : colors.onSurface;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.primary : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(tap),
          child: Container(
            constraints: BoxConstraints(minHeight: icon == null ? 50 : 76),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: selected ? fg : _accent(colors), size: 22),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: Text(
                    label,
                    textAlign: icon == null ? TextAlign.center : null,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                      letterSpacing: 0,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget chips<T>(
    Map<T, String> choices,
    T? selected,
    void Function(T?) update,
  ) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final e in choices.entries)
        ChoiceChip(
          label: Text(e.value, softWrap: true),
          selected: selected == e.key,
          showCheckmark: false,
          selectedColor: colors.primary,
          labelStyle: TextStyle(
            color: selected == e.key ? colors.onPrimary : colors.onSurface,
          ),
          onSelected: (v) => setState(() => update(v ? e.key : null)),
        ),
    ],
  );
  List<Widget> cravingPage() {
    final labels = [
      l.pickComfort,
      l.pickLight,
      l.pickPizza,
      l.pickExplore,
      l.pickCoffee,
      l.pickSweet,
      l.pickStreet,
    ];
    const icons = [
      Icons.lunch_dining_outlined,
      Icons.eco_outlined,
      Icons.local_pizza_outlined,
      Icons.explore_outlined,
      Icons.local_cafe_outlined,
      Icons.cake_outlined,
      Icons.kebab_dining_outlined,
    ];
    return [
      heading(l.pickCraving),
      Text(l.pickMany, style: TextStyle(color: colors.onSurfaceVariant)),
      const SizedBox(height: 22),
      grid([
        for (final c in Craving.values)
          option(labels[c.index], filters.cravings.contains(c), () {
            if (!filters.cravings.remove(c)) filters.cravings.add(c);
          }, icon: icons[c.index]),
        option(
          l.pickSurprise,
          filters.cravings.isEmpty,
          filters.cravings.clear,
          icon: Icons.casino_outlined,
        ),
      ]),
      const SizedBox(height: 24),
      FilledButton(onPressed: () => go(_Step.filters), child: Text(l.pickNext)),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: () {
          filters = PickFilters();
          rotation++;
          go(_Step.results);
        },
        icon: const Icon(Icons.shuffle_rounded),
        label: Text(l.pickQuick),
        style: TextButton.styleFrom(foregroundColor: _accent(colors)),
      ),
    ];
  }

  List<Widget> filterPage() {
    final budgets = [
      l.pickUnder,
      for (final b in ['100–<200', '200–<350', '350–<500', '500+'])
        '\u2066$b\u2069',
    ];
    final areas =
        dishes!.map((d) => d.area).where((a) => a.isNotEmpty).toSet().toList()
          ..sort();
    final hasHours = dishes!.any((d) => d.place.openingSchedule != null);
    return [
      heading('${l.pickBudget} · ${l.msCurrency}'),
      grid([
        for (var i = 0; i < budgets.length; i++)
          option(budgets[i], filters.budget == i, () => filters.budget = i),
        option(l.pickAny, filters.budget == null, () => filters.budget = null),
      ]),
      const SizedBox(height: 26),
      heading(l.pickWhere),
      if (locating)
        const InlineLoading()
      else ...[
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(l.pickAnywhere),
              selected: filters.area == null && filters.origin == null,
              onSelected: (_) => setState(() {
                filters.area = null;
                filters.origin = null;
              }),
            ),
            ChoiceChip(
              label: Text(l.pickNear),
              selected: filters.origin != null,
              onSelected: (_) => near(),
            ),
          ],
        ),
        if (areas.isNotEmpty) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey(filters.area),
            initialValue: filters.area,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: l.pickArea,
              prefixIcon: const Icon(Icons.place_outlined),
            ),
            items: [
              for (final area in areas)
                DropdownMenuItem(
                  value: area,
                  child: Text(area, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() {
              filters.area = v;
              filters.origin = null;
            }),
          ),
        ],
      ],
      const SizedBox(height: 16),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: AlignmentDirectional.centerStart,
        title: Text(l.pickFilters),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.discoveryOpenNow),
            subtitle: hasHours ? null : Text(l.pickNoHours),
            value: filters.open,
            onChanged: hasHours
                ? (v) => setState(() => filters.open = v)
                : null,
          ),
          Text(l.pickMeal),
          chips(
            {
              PickMeal.breakfast: l.pickMorning,
              PickMeal.lunch: l.pickLunch,
              PickMeal.dinner: l.pickDinner,
            },
            filters.meal,
            (v) => filters.meal = v,
          ),
          if (dishes!.any(
            (d) => d.place.verifiedOptions('diningEvidence').isNotEmpty,
          )) ...[
            const SizedBox(height: 14),
            Text(l.discoveryDining),
            chips(
              {'dine_in': l.discoveryDineIn, 'takeaway': l.discoveryTakeaway},
              filters.dining,
              (v) => filters.dining = v,
            ),
          ],
          if (dishes!.any(
            (d) => d.place.verifiedOptions('dietaryEvidence').isNotEmpty,
          )) ...[
            const SizedBox(height: 14),
            Text(l.discoveryDietary),
            chips(
              {
                'vegetarian': l.discoveryVegetarian,
                'vegan': l.discoveryVegan,
                'halal': l.discoveryHalal,
                'gluten_free': l.discoveryGlutenFree,
              },
              filters.diet,
              (v) => filters.diet = v,
            ),
            Text(l.pickDiet, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: locating ? null : () => go(_Step.results),
        child: Text(l.pickFind),
      ),
    ];
  }

  List<Widget> resultPage() {
    final saved = step == _Step.saved;
    final rows = saved
        ? dishes!.where((d) => d.item['saved'] == true).toList()
        : results;
    return [
      heading(saved ? l.pickSaved : l.pickPicks),
      if (rows.isEmpty) ...[
        const SizedBox(height: 30),
        const Center(child: _DishPickMark(size: 42)),
        const SizedBox(height: 16),
        Text(
          saved ? l.pickEmptySaved : l.pickEmpty,
          textAlign: TextAlign.center,
        ),
        if (!saved) ...[
          const SizedBox(height: 10),
          Text(
            l.pickStrict,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ],
      ],
      for (final (i, dish) in rows.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: card(
            dish,
            saved ? null : [l.pickBest, l.pickTry, l.pickDifferent][i],
          ),
        ),
      if (!saved) ...[
        if (dishes!.where((d) => filters.accepts(d, DateTime.now())).length >
            rows.length)
          FilledButton.icon(
            onPressed: () => setState(() => select(more: true)),
            icon: const Icon(Icons.shuffle),
            label: Text(l.pickMore),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => go(_Step.filters),
          child: Text(l.pickEdit),
        ),
        const SizedBox(height: 12),
        Text(
          l.dirPartialMenu,
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    ];
  }

  Widget card(PickDish d, String? title) {
    final text = Theme.of(context).textTheme;
    final r = d.place, info = d.item, saved = info['saved'] == true;
    final reason = info['peer'] == true
        ? l.pickPeer
        : info['preferred'] == true
        ? l.recommendationsTaste
        : filters.cravings.isNotEmpty
        ? l.pickReason
        : store.followedRestaurants.contains(r.id)
        ? l.recommendationsFollowed
        : info['bookmarked'] == true
        ? l.pickBookmark
        : l.pickMenu;
    final photo = store.posts
        .where(
          (p) =>
              store.showsPost(p) &&
              (p.businessRestaurantId ?? p.authorRestaurantId) == r.id &&
              p.businessMenuItemId == d.id,
        )
        .expand((p) => p.attachments)
        .where((a) => !a.video && a.path.startsWith('local-media:'))
        .firstOrNull;
    void open() => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MenuItemDetail(restaurantId: r.id, itemId: d.id),
      ),
    );
    return Material(
      color: colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null)
            AspectRatio(
              aspectRatio: 2.4,
              child: RemoteMediaImage(photo.path.substring(12), client: media),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title ?? d.category,
                        style: text.labelLarge?.copyWith(
                          color: colors.tertiary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: saved ? l.pickRemove : l.pickSave,
                      onPressed: busy.contains(d.key) ? null : () => save(d),
                      icon: busy.contains(d.key)
                          ? const SizedBox(
                              width: 24,
                              child: InlineLoading(compact: true),
                            )
                          : Icon(
                              saved ? Icons.bookmark : Icons.bookmark_outline,
                              color: _accent(colors),
                            ),
                    ),
                  ],
                ),
                InkWell(
                  onTap: open,
                  child: Row(
                    children: [
                      RestaurantLogo(r, size: 48, radius: 14, decodeWidth: 144),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              d.name,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              Localizations.localeOf(context).languageCode ==
                                          'ar' &&
                                      r.arabicName.isNotEmpty
                                  ? r.arabicName
                                  : r.name,
                              style: text.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    Text(
                      menuPrice(context, d.price, currency: info['currency']),
                      style: text.labelLarge,
                    ),
                    if (info['average'] case final num rating)
                      Text('★ ${rating.toStringAsFixed(1)} (${info['count']})'),
                    if (d.km case final km?)
                      Text(l.pickDistance(km.toStringAsFixed(1))),
                    if (r.openingSchedule?.isOpenAt(DateTime.now()) == true)
                      Text(l.listingOpenNow),
                  ],
                ),
                if (title != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    reason,
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                const Divider(height: 1),
                TextButton.icon(
                  onPressed: open,
                  style: TextButton.styleFrom(foregroundColor: _accent(colors)),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                  label: Text(l.pickView),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SocialScope.of(context);
    if (!current) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l.profileUnavailable)),
      );
    }
    return PopScope(
      canPop: step == _Step.craving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('DishPick'),
          leading: BackButton(onPressed: back),
          actions: [
            if (step != _Step.saved)
              IconButton(
                tooltip: l.pickSaved,
                onPressed: () => go(_Step.saved),
                icon: const Icon(Icons.bookmarks_outlined),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: ListView(
                key: ValueKey((step, rotation)),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  if (step == _Step.craving)
                    ...cravingPage()
                  else if (failed) ...[
                    Text(l.pickError),
                    TextButton(
                      onPressed: () {
                        setState(() => failed = false);
                        load();
                      },
                      child: Text(l.retry),
                    ),
                  ] else if (dishes == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: InlineLoading(),
                    )
                  else if (step == _Step.filters)
                    ...filterPage()
                  else
                    ...resultPage(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
