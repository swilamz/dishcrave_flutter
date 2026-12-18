import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'business_dashboard_repository.dart';
import 'business_metric_trend.dart';
import 'composer.dart' show openBusinessStory;
import 'l10n/app_localizations.dart';
import 'post_engagement.dart';
import 'post_widgets.dart';
import 'public_profile.dart';
import 'relative_time.dart';
import 'restaurant_media_viewer.dart';
import 'restaurant_logo.dart';
import 'restaurant_profile_repository.dart';
import 'social_models.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'widgets.dart';

class BusinessDashboardScreen extends StatefulWidget {
  const BusinessDashboardScreen({
    super.key,
    required this.id,
    required this.viewerUid,
    required this.onProfile,
    required this.onEdit,
    required this.onMedia,
    required this.onFollowers,
    required this.draftBuilder,
    this.repository,
    this.notice,
    this.imageBuilder,
    this.avatarBuilder,
    this.engagementBuilder,
    this.onPost,
    this.now,
  });
  final String id, viewerUid;
  final Future<void> Function(RestaurantProfileData) onProfile,
      onEdit,
      onMedia,
      onFollowers;
  final WidgetBuilder draftBuilder;
  final BusinessDashboardRepository? repository;
  final Widget? notice;
  final RestaurantImageBuilder? imageBuilder;
  final Widget Function(String uid, String name)? avatarBuilder;
  final Widget Function(String postId)? engagementBuilder;
  final ValueChanged<FoodPost>? onPost;
  final DateTime Function()? now;
  @override
  State<BusinessDashboardScreen> createState() =>
      _BusinessDashboardScreenState();
}

class _BusinessDashboardScreenState extends State<BusinessDashboardScreen> {
  late final repo = widget.repository ?? FirestoreBusinessDashboardRepository();
  late Stream<RestaurantProfileData?> restaurant = repo.profiles.restaurant(
    widget.id,
  );
  @override
  void didUpdateWidget(BusinessDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id || widget.viewerUid != oldWidget.viewerUid) {
      restaurant = repo.profiles.restaurant(widget.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (widget.repository == null) {
      // Management data comes from the store's authenticated membership
      // query; ordinary profile reads use the public projection only.
      final store = SocialScope.of(context);
      if (store.profileUserId != widget.viewerUid) {
        return _StatePanel(title: l.bdRestricted);
      }
      if (store.businessContextLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (store.businessContextError != null) {
        return _StatePanel(
          title: l.bizLoadError,
          retry: store.connectBusinessContext,
        );
      }
      return _content(store.managedBusiness(widget.id), l);
    }
    return StreamBuilder<RestaurantProfileData?>(
      key: ObjectKey(restaurant),
      stream: restaurant,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _StatePanel(
            title: l.bizLoadError,
            retry: () => setState(
              () => restaurant = repo.profiles.restaurant(widget.id),
            ),
          );
        }
        return _content(snapshot.data, l);
      },
    );
  }

  Widget _content(RestaurantProfileData? r, AppLocalizations l) {
    if (r == null) return widget.draftBuilder(context);
    if (!r.canManage(widget.viewerUid)) {
      return _StatePanel(title: l.bdRestricted);
    }
    return _OwnerContent(
      key: ValueKey('${widget.id}/${widget.viewerUid}'),
      r: r,
      repo: repo,
      config: widget,
    );
  }
}

class _OwnerContent extends StatefulWidget {
  const _OwnerContent({
    super.key,
    required this.r,
    required this.repo,
    required this.config,
  });
  final RestaurantProfileData r;
  final BusinessDashboardRepository repo;
  final BusinessDashboardScreen config;
  @override
  State<_OwnerContent> createState() => _OwnerContentState();
}

class _OwnerContentState extends State<_OwnerContent> {
  int days = 7, tab = 0;
  final reviewLimit = 30, mentionLimit = 20;
  late DateTime since;
  late Stream<BusinessMetrics> metrics;
  late Future<BusinessPostCount> tagged;
  late Stream<String> note;
  late Stream<List<FoodPost>> mentions;
  late Stream<List<RestaurantFeedback>> reviews;
  String rankingKey = '';
  Future<List<FoodPost>>? ranking;
  Stream<String> _watchReviewNote() => widget.repo.reviewNote(
    widget.config.viewerUid,
    restaurantId: widget.r.id,
  );
  DateTime now() => (widget.config.now ?? DateTime.now)();
  void period() {
    since = dashboardPeriodStart(now(), days);
    metrics = widget.repo.metrics(widget.r.id, since, days: days);
    tagged = widget.repo.taggedCount(widget.r.id, since, days: days);
    rankingKey = '';
    ranking = null;
  }

  @override
  void initState() {
    super.initState();
    period();
    note = _watchReviewNote();
    mentions = widget.repo.profiles.mentions(widget.r.id, 50);
    reviews = widget.repo.profiles.feedback(widget.r.id, reviewLimit);
  }

  Widget image(String id, BoxFit fit, int? width) =>
      (widget.config.imageBuilder ??
      (id, fit, width) =>
          restaurantImage(context, id, fit, width))(id, fit, width);
  Widget avatar(String uid, String name) =>
      widget.config.avatarBuilder?.call(uid, name) ??
      UserAvatar(uid, name, onTap: () => openUserProfile(context, uid));
  ButtonStyle get quiet => TextButton.styleFrom(
    foregroundColor: Theme.of(context).brightness == Brightness.dark
        ? Theme.of(context).colorScheme.onSurface
        : Theme.of(context).colorScheme.primary,
  );
  void open(FoodPost post) => widget.config.onPost != null
      ? widget.config.onPost!(post)
      : openPost(context, post);
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        r = widget.r,
        scheme = Theme.of(context).colorScheme;
    final completion =
        [
          r.logo.isNotEmpty,
          r.cover.isNotEmpty,
          r.description.isNotEmpty,
          r.address.isNotEmpty,
          r.hours.isNotEmpty,
          r.media('menuIds').isNotEmpty,
          r.values['contactComplete'] == true,
        ].where((v) => v).length /
        7;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          key: PageStorageKey('business-dashboard-${r.id}'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.config.notice != null) widget.config.notice!,
                    Text(
                      l.bizDashboard,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.bizGreeting,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: RestaurantLogo(
                            r,
                            size: 58,
                            radius: 12,
                            decodeWidth: 240,
                            imageBuilder: widget.config.imageBuilder,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.rich(
                                TextSpan(
                                  text: r.name,
                                  children: [
                                    if (r.verified)
                                      WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                start: 6,
                                              ),
                                          child: Tooltip(
                                            message: l.rpVerified,
                                            child: Icon(
                                              Icons.verified,
                                              size: 20,
                                              color: scheme.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _verificationLabel(
                                  l,
                                  r.text('verificationStatus'),
                                ),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                              if (r.location.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    r.location,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      style: quiet.copyWith(
                        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                        alignment: AlignmentDirectional.centerStart,
                      ),
                      onPressed: () => widget.config.onFollowers(r),
                      child: Text(l.rpFollowers(r.followers)),
                    ),
                    StreamBuilder<String>(
                      stream: note,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return _StatePanel(
                            title: l.bdNoteError,
                            retry: () =>
                                setState(() => note = _watchReviewNote()),
                          );
                        }
                        if (snapshot.data?.isNotEmpty != true) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.bdReviewUpdate,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 6),
                                Text(snapshot.data!),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l.bdPerformance,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final d in [7, 30, 90])
                          ChoiceChip(
                            key: ValueKey('dashboard-period-$d'),
                            label: Text(l.bdPeriod(d)),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            selected: d == days,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                              color: d == days
                                  ? scheme.onPrimary
                                  : scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                            selectedColor: scheme.primary,
                            onSelected: (_) {
                              if (d != days) {
                                setState(() {
                                  days = d;
                                  period();
                                });
                              }
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.bdComparison(days),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    _metrics(),
                    if (completion < 1) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    l.bizCompletion,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  NumberFormat.percentPattern(l.localeName)
                                      .format(completion),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: completion,
                                minHeight: 4,
                                backgroundColor: scheme.outlineVariant,
                                semanticsLabel: l.bizCompletion,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              style: quiet,
                              onPressed: () => widget.config.onEdit(r),
                              child: Text(l.bdCompleteProfile),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      l.bdManage,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: scheme.outlineVariant),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          _ManageRow(
                            icon: Icons.add_photo_alternate_outlined,
                            title: l.addStory,
                            onTap: () => openBusinessStory(context, r.id),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          _ManageRow(
                            icon: Icons.storefront_outlined,
                            title: l.bizProfile,
                            onTap: () => widget.config.onProfile(r),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          _ManageRow(
                            icon: Icons.edit_outlined,
                            title: l.bizEdit,
                            onTap: () => widget.config.onEdit(r),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          _ManageRow(
                            icon: Icons.photo_library_outlined,
                            title: l.rpManageMedia,
                            onTap: () => widget.config.onMedia(r),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: 20),
                            Semantics(
                              selected: tab == i,
                              button: true,
                              child: InkWell(
                                onTap: () => setState(() => tab = i),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        width: 2,
                                        color: tab == i
                                            ? scheme.primary
                                            : Colors.transparent,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    [l.bizMentions, l.bizTop, l.bizFeedback][i],
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(
                                          color: tab == i
                                              ? scheme.onSurface
                                              : scheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            if (tab == 2) _feedback() else _posts(),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  Widget _metrics() {
    final l = AppLocalizations.of(context);
    return StreamBuilder<BusinessMetrics>(
      key: ObjectKey(metrics),
      stream: metrics,
      builder: (context, m) => FutureBuilder<BusinessPostCount>(
        key: ObjectKey(tagged),
        future: tagged,
        builder: (context, t) {
          final cards = [
            _MetricTile(
              key: const ValueKey('dashboard-metric-views'),
              label: l.bizViews,
              value: m.hasError ? null : m.data?.views,
              trend: m.hasError ? null : m.data?.series('views'),
              loading: !m.hasData && !m.hasError,
              failed: m.hasError,
              icon: Icons.visibility_outlined,
              retry: () => setState(
                () => metrics = widget.repo.metrics(
                  widget.r.id,
                  since,
                  days: days,
                ),
              ),
            ),
            _MetricTile(
              key: const ValueKey('dashboard-metric-saves'),
              label: l.bizSaves,
              value: m.hasError ? null : m.data?.saves,
              trend: m.hasError ? null : m.data?.series('saves'),
              loading: !m.hasData && !m.hasError,
              failed: m.hasError,
              icon: Icons.bookmark_border,
              retry: () => setState(
                () => metrics = widget.repo.metrics(
                  widget.r.id,
                  since,
                  days: days,
                ),
              ),
            ),
            _MetricTile(
              key: const ValueKey('dashboard-metric-tagged'),
              label: l.bizTagged,
              value: t.hasError ? null : t.data?.current,
              trend: t.hasError ? null : t.data?.trend,
              loading: !t.hasData && !t.hasError,
              failed: t.hasError,
              icon: Icons.alternate_email,
              retry: () => setState(() {
                tagged = widget.repo.taggedCount(
                  widget.r.id,
                  since,
                  days: days,
                );
              }),
            ),
            _MetricTile(
              key: const ValueKey('dashboard-metric-directions'),
              label: l.bizDirections,
              value: m.hasError ? null : m.data?.directions,
              trend: m.hasError ? null : m.data?.series('directions'),
              loading: !m.hasData && !m.hasError,
              failed: m.hasError,
              icon: Icons.directions_outlined,
              retry: () => setState(
                () => metrics = widget.repo.metrics(
                  widget.r.id,
                  since,
                  days: days,
                ),
              ),
            ),
          ];
          return LayoutBuilder(
            builder: (context, c) {
              // Keep padding fixed and scale the space available for labels.
              final labelSize = Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .fontSize!;
              final scale =
                  MediaQuery.textScalerOf(context).scale(labelSize) / labelSize;
              final minCardWidth = 32 + 100 * scale;
              final columns =
                  c.maxWidth >= 4 * minCardWidth + 36 && c.maxWidth >= 650
                  ? 4
                  : c.maxWidth >= 2 * minCardWidth + 12
                  ? 2
                  : 1;
              final width = (c.maxWidth - (columns - 1) * 12) / columns;
              // Intrinsic sizing is bounded to four cards; each row shares its tallest
              // label height, preserving the grid at Arabic and accessibility scales.
              return Column(
                children: [
                  for (
                    var start = 0;
                    start < cards.length;
                    start += columns
                  ) ...[
                    if (start > 0) const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (
                            var i = start;
                            i < (start + columns).clamp(0, cards.length);
                            i++
                          ) ...[
                            if (i > start) const SizedBox(width: 12),
                            SizedBox(width: width, child: cards[i]),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _posts() {
    final l = AppLocalizations.of(context);
    return StreamBuilder<List<FoodPost>>(
      stream: mentions,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: _StatePanel(
              title: l.rpMentionsError,
              retry: () => setState(
                () => mentions = widget.repo.profiles.mentions(widget.r.id, 50),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const SliverToBoxAdapter(child: _Loading());
        }
        final recent = snapshot.data!
            .where((p) => p.createdAt != null && !p.createdAt!.isBefore(since))
            .toList();
        if (recent.isEmpty) {
          return SliverToBoxAdapter(
            child: _StatePanel(
              title: l.bdNoMentions,
              body: l.bdNoMentionsBody,
              icon: Icons.alternate_email,
            ),
          );
        }
        Widget content(List<FoodPost> posts) => SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: posts.length + (tab == 1 ? 1 : 0),
            itemBuilder: (context, index) {
              if (tab == 1 && index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    l.bdTopHint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return _post(posts[index - (tab == 1 ? 1 : 0)]);
            },
          ),
        );
        if (tab == 0) return content(recent.take(mentionLimit).toList());
        final key =
            '$days/${recent.map((p) => '${p.id}:${p.revision}').join(',')}';
        if (key != rankingKey) {
          rankingKey = key;
          ranking = widget.repo.topPosts(recent);
        }
        return FutureBuilder<List<FoodPost>>(
          future: ranking,
          builder: (context, ranked) {
            if (ranked.hasError) {
              return SliverToBoxAdapter(
                child: _StatePanel(
                  title: l.bdTopError,
                  retry: () => setState(() {
                    rankingKey = '';
                  }),
                ),
              );
            }
            if (!ranked.hasData) {
              return const SliverToBoxAdapter(child: _Loading());
            }
            return content(ranked.data!.take(5).toList());
          },
        );
      },
    );
  }

  Widget _post(FoodPost post) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SocialActor(
          uid: post.author,
          name: post.authorName,
          restaurantId: post.authorRestaurantId,
          builder: (context, actor) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              actor.isBusiness
                  ? actor.avatar(context)
                  : avatar(post.author, actor.name),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => actor.open(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          actor.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ),
                    if (post.createdAt != null) RelativeTime(post.createdAt!),
                  ],
                ),
              ),
              SizedBox(
                width: 64,
                height: 64,
                child: InkWell(
                  onTap: () => open(post),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: post.video
                        ? restaurantImage(
                            context,
                            post.media.replaceFirst('local-media:', ''),
                            BoxFit.cover,
                            240,
                            thumbnail: true,
                          )
                        : image(
                            post.media.replaceFirst('local-media:', ''),
                            BoxFit.cover,
                            240,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(post.caption, maxLines: 3, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        widget.config.engagementBuilder?.call(post.id) ??
            PostEngagementLine(id: post.id),
        TextButton(
          style: quiet,
          onPressed: () => open(post),
          child: Text(AppLocalizations.of(context).rpViewPost),
        ),
        const Divider(height: 16),
      ],
    ),
  );
  Widget _feedback() => StreamBuilder<List<RestaurantFeedback>>(
    stream: reviews,
    builder: (context, snapshot) {
      final l = AppLocalizations.of(context);
      if (snapshot.hasError) {
        return SliverToBoxAdapter(
          child: _StatePanel(
            title: l.rpFeedbackError,
            retry: () => setState(
              () => reviews = widget.repo.profiles.feedback(
                widget.r.id,
                reviewLimit,
              ),
            ),
          ),
        );
      }
      if (!snapshot.hasData) return const SliverToBoxAdapter(child: _Loading());
      if (snapshot.data!.isEmpty) {
        return SliverToBoxAdapter(
          child: _StatePanel(
            title: l.rpNoFeedback,
            body: l.rpNoFeedbackBody,
            icon: Icons.chat_bubble_outline,
          ),
        );
      }
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            final review = snapshot.data![index];
            return SocialActor(
              uid: review.uid,
              name: review.name,
              restaurantId: review.authorRestaurantId,
              builder: (context, actor) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    actor.isBusiness
                        ? actor.avatar(context)
                        : avatar(review.uid, actor.name),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => actor.open(context),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                actor.name,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                          ),
                          if (review.rating != null)
                            Text(
                              '${NumberFormat.decimalPattern(l.localeName).format(review.rating)}/${NumberFormat.decimalPattern(l.localeName).format(5)}',
                            ),
                          const SizedBox(height: 6),
                          Text(review.text),
                          if (review.createdAt != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: RelativeTime(review.createdAt!),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.trend,
    required this.icon,
    required this.loading,
    required this.failed,
    required this.retry,
  });
  final String label;
  final int? value;
  final BusinessMetricSeries? trend;
  final IconData icon;
  final bool loading, failed;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), l = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 20,
            color: theme.brightness == Brightness.dark
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          if (loading)
            const SizedBox(
              height: 28,
              width: 28,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (failed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.bdMetricError, style: theme.textTheme.bodySmall),
                TextButton(
                  onPressed: retry,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    padding: EdgeInsets.zero,
                  ),
                  child: Text(l.retry),
                ),
              ],
            )
          else
            Text(
              NumberFormat.decimalPattern(l.localeName).format(value ?? 0),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (!loading && !failed && trend != null) ...[
            const SizedBox(height: 8),
            BusinessMetricTrend(trend!),
          ],
        ],
      ),
    );
  }
}

class _ManageRow extends StatelessWidget {
  const _ManageRow({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    trailing: Icon(
      Icons.chevron_right,
      textDirection: Directionality.of(context),
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    onTap: onTap,
  );
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.title,
    this.body,
    this.retry,
    this.icon = Icons.cloud_off_outlined,
  });
  final String title;
  final String? body;
  final VoidCallback? retry;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 28,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (body != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                body!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (retry != null)
            TextButton(
              onPressed: retry,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              child: Text(AppLocalizations.of(context).retry),
            ),
        ],
      ),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

String _verificationLabel(AppLocalizations l, String status) =>
    switch (status) {
      'approved' => l.bizApproved,
      'rejected' => l.bizRejected,
      'changes_requested' => l.bizChanges,
      'draft' => l.bizDraft,
      _ => l.bizPending,
    };
