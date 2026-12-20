import 'package:flutter/material.dart';

import 'business.dart';
import 'dish_plate_icon.dart';
import 'inline_loading.dart';
import 'l10n/app_localizations.dart';
import 'menu_item_detail.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'widgets.dart';

Color _accent(ThemeData theme) => theme.brightness == Brightness.dark
    ? Color.lerp(theme.colorScheme.primary, theme.colorScheme.onPrimary, .64)!
    : theme.colorScheme.primary;

class TasteMatch {
  TasteMatch(Map<String, dynamic> row)
    : uid = row['uid'] as String,
      name = row['name'] as String,
      handle = row['handle'] as String,
      count = row['count'] as int,
      overlap = row['overlap'] as int,
      topics = (row['topics'] as List? ?? []).cast<String>(),
      score = row['score'] as int?,
      dishes = (row['dishes'] as List? ?? []).cast<Map<String, dynamic>>(),
      places = (row['places'] as List? ?? []).cast<Map<String, dynamic>>();

  final String uid, name, handle;
  final int count, overlap;
  final List<String> topics;
  final int? score;
  final List<Map<String, dynamic>> dishes, places;

  String label(AppLocalizations l) {
    if (count == 0) return overlap > 0 ? l.tasteTopics(overlap) : l.tasteNone;
    if (count < 5) return l.tasteEarly;
    return count < 15 ? l.tasteEstimate : l.tasteMatch;
  }
}

class TasteSection extends StatefulWidget {
  const TasteSection({super.key, this.target, this.creators});
  final String? target;
  final Widget Function(Set<String> shown)? creators;
  @override
  State<TasteSection> createState() => _TasteSectionState();
}

class _TasteSectionState extends State<TasteSection> {
  late Future<Map<String, dynamic>> request = load();
  Future<Map<String, dynamic>> load() {
    final s = SocialScope.read(context);
    final target = widget.target;
    return s.remotePosts!.media.socialRequest(
      '/v1/taste/matches${target == null ? '' : '?target=${Uri.encodeQueryComponent(target)}'}',
      {},
      method: 'GET',
      expectedUid: s.profileUserId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final viewer = s.profileUserId;
    final l = AppLocalizations.of(context);
    final discover = widget.target == null;
    if (viewer == null ||
        s.tasteEnabled == false ||
        s.isBusinessContext ||
        s.remotePosts == null ||
        s.isBlocked(widget.target)) {
      return widget.creators?.call({}) ?? const SizedBox.shrink();
    }
    return FutureBuilder<Map<String, dynamic>>(
      future: request,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final matches = ((data?['matches'] as List?) ?? [])
            .cast<Map<String, dynamic>>()
            .map(TasteMatch.new)
            .where((m) => !s.isBlocked(m.uid) && m.uid != viewer)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot.hasError)
              Padding(
                padding: const EdgeInsets.all(12),
                child: _Retry(onRetry: () => setState(() => request = load())),
              )
            else if (data == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: InlineLoading(compact: true),
              )
            else if (data['enabled'] != false && discover) ...[
              SectionHeading(l.tastePeople),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: _Panel(
                  child: matches.isEmpty
                      ? _Summary(title: l.tasteMatch, subtitle: l.tasteDiscover)
                      : Column(
                          children: [
                            for (final m in matches) ...[
                              if (m != matches.first) const Divider(height: 24),
                              _CreatorMatch(match: m),
                            ],
                          ],
                        ),
                ),
              ),
            ] else if (!discover && matches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: TasteProfileCard(match: matches.first),
              ),
            if (widget.creators != null)
              widget.creators!(matches.map((m) => m.uid).toSet()),
          ],
        );
      },
    );
  }
}

class _CreatorMatch extends StatelessWidget {
  const _CreatorMatch({required this.match});
  final TasteMatch match;
  @override
  Widget build(BuildContext context) => SocialActor(
    uid: match.uid,
    name: match.name,
    handle: match.handle,
    builder: (context, actor) {
      if (actor.profileObscured || actor.isBusiness) {
        return const SizedBox.shrink();
      }
      final l = AppLocalizations.of(context);
      return InkWell(
        onTap: () => actor.open(context),
        child: _Summary(
          leading: actor.avatar(context),
          title: actor.name,
          subtitle: match.count > 0
              ? l.tasteShared(match.count)
              : l.tasteTopics(match.overlap),
          score: match.score,
          arrow: true,
        ),
      );
    },
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.title,
    required this.subtitle,
    this.leading,
    this.score,
    this.arrow = false,
  });
  final String title, subtitle;
  final Widget? leading;
  final int? score;
  final bool arrow;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = score;
    final compact =
        MediaQuery.textScalerOf(context).scale(14) > 18 ||
        MediaQuery.sizeOf(context).width < 355;
    final percent = Text(
      '$value%',
      textDirection: TextDirection.ltr,
      style: theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: _accent(theme),
      ),
    );
    return Row(
      children: [
        leading ?? DishPlateIcon(size: 32, color: _accent(theme)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              if (value != null && compact) percent,
            ],
          ),
        ),
        if (value != null && !compact) ...[const SizedBox(width: 8), percent],
        if (arrow) ...[
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right, size: 20),
        ],
      ],
    );
  }
}

class TasteProfileCard extends StatelessWidget {
  const TasteProfileCard({super.key, required this.match});
  final TasteMatch match;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.maybeOf(context);
    final viewer = store?.profileUserId;
    return Semantics(
      button: true,
      hint: l.tasteDetails,
      child: _Panel(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (context) => FractionallySizedBox(
            heightFactor: .78,
            child: Builder(
              builder: (context) {
                final current = SocialScope.maybeOf(context);
                if (current?.tasteEnabled == false ||
                    current?.profileUserId != viewer ||
                    current?.isBlocked(match.uid) == true ||
                    current?.isBusinessContext == true) {
                  return Center(child: Text(l.profileUnavailable));
                }
                return TasteDetails(match: match);
              },
            ),
          ),
        ),
        child: _Summary(
          title: l.tasteMatch,
          subtitle: match.count > 0
              ? l.tasteShared(match.count)
              : match.label(l),
          score: match.score,
          arrow: true,
        ),
      ),
    );
  }
}

class TasteDetails extends StatelessWidget {
  const TasteDetails({super.key, required this.match});
  final TasteMatch match;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        _Summary(
          title: match.name,
          subtitle: match.label(l),
          score: match.score,
        ),
        const SizedBox(height: 16),
        Text(
          l.tasteAbout,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
        ),
        if (match.topics.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(l.tasteCommon, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final topic in match.topics) Chip(label: Text(topic)),
            ],
          ),
        ],
        for (final group in [
          (l.tasteDishes, match.dishes),
          (l.tastePlaces, match.places),
        ])
          if (group.$2.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              group.$1,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Table(
              columnWidths: const {
                0: FlexColumnWidth(2.2),
                1: FlexColumnWidth(),
                2: FlexColumnWidth(),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    const SizedBox.shrink(),
                    for (final text in [l.tasteYou, l.tastePeer])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          text,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                  ],
                ),
                for (final row in group.$2)
                  TableRow(
                    children: [
                      InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => row['itemId'] == null
                                ? RestaurantBusinessProfile(
                                    id: row['restaurantId'],
                                  )
                                : MenuItemDetail(
                                    restaurantId: row['restaurantId'],
                                    itemId: row['itemId'],
                                  ),
                          ),
                        ),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          alignment: AlignmentDirectional.centerStart,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row['name'] ?? row['restaurant'],
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: _accent(theme),
                                ),
                              ),
                              if (row['name'] != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  row['restaurant'],
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      for (final key in ['rating', 'peerRating'])
                        Center(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.center,
                            children: [
                              Icon(
                                Icons.star_rounded,
                                size: 17,
                                color: theme.colorScheme.tertiary,
                              ),
                              Text(
                                '${row[key]}',
                                style: theme.textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ],
      ],
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(l.tasteFailed),
        TextButton(onPressed: onRetry, child: Text(l.retry)),
      ],
    );
  }
}

class TasteSetting extends StatefulWidget {
  const TasteSetting({super.key});
  @override
  State<TasteSetting> createState() => _TasteSettingState();
}

class _TasteSettingState extends State<TasteSetting> {
  bool? enabled;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    sync();
  }

  Future<void> sync([bool? value]) async {
    final store = SocialScope.read(context);
    busy = true;
    try {
      final result = await store.remotePosts!.media.socialRequest(
        '/v1/taste/preferences',
        {'enabled': ?value},
        method: value == null ? 'GET' : 'PUT',
        expectedUid: store.profileUserId,
      );
      if (mounted) {
        enabled = result['enabled'] as bool;
        store.updateTasteSetting(enabled!);
      }
    } catch (_) {
      if (mounted) enabled = null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = ListTileTheme.of(context);
    final icon = Icon(
      Icons.restaurant_menu_outlined,
      size: 22,
      color: theme.iconColor,
    );
    final title = Text(l.tasteMatch, style: theme.titleTextStyle);
    if (enabled == null) {
      return ListTile(
        leading: icon,
        title: title,
        subtitle: busy ? null : Text(l.tasteFailed),
        trailing: busy
            ? const SizedBox(width: 52, child: InlineLoading(compact: true))
            : IconButton(
                tooltip: l.retry,
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  setState(() => busy = true);
                  sync();
                },
              ),
      );
    }
    return SwitchListTile(
      secondary: icon,
      contentPadding: theme.contentPadding,
      title: title,
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(l.tastePrivacy, style: theme.subtitleTextStyle),
      ),
      value: enabled!,
      onChanged: busy
          ? null
          : (v) {
              setState(() => busy = true);
              sync(v);
            },
    );
  }
}
