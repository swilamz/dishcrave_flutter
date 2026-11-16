import 'business_place_card.dart';
import 'verification_email_ui.dart';
import 'business.dart';
import 'public_profile.dart';
import 'relative_time.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'package:flutter/material.dart';

import 'data.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'post_widgets.dart';
import 'discovery.dart';
import 'profile.dart';
import 'composer.dart';
import 'demo_map.dart';
import 'ios_refresh.dart';

class SocialShell extends StatefulWidget {
  const SocialShell({super.key, required this.onSignOut, this.initialTab = 0});
  final Future<void> Function() onSignOut;
  final int initialTab;
  @override
  State<SocialShell> createState() => _SocialShellState();
}

class _SocialShellState extends State<SocialShell> {
  late int tab = widget.initialTab.clamp(0, 4);
  late final pages = PageController(initialPage: tab);
  final homeKey = GlobalKey<HomeFeedState>();
  void selectTab(int value) {
    FocusScope.of(context).unfocus();
    if (value == 0 && tab == 0) {
      homeKey.currentState?.returnToTop();
      return;
    }
    setState(() => tab = value);
    pages.jumpToPage(value);
  }

  Future<void> createMenu() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  AppLocalizations.of(context).completion8,
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: BrandIcon(
                  Icons.collections_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(AppLocalizations.of(context).ui24),
                subtitle: Text(AppLocalizations.of(context).ui70),
                trailing: const BrandIcon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, 'post'),
              ),
              ListTile(
                leading: BrandIcon(
                  Icons.rate_review_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(AppLocalizations.of(context).ui96),
                subtitle: Text(AppLocalizations.of(context).ui13),
                trailing: const BrandIcon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, 'review'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'post') {
      selectTab(2);
      return;
    }
    final place = await showModalBottomSheet<Restaurant>(
      context: context,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                AppLocalizations.of(context).completion45,
                style: Theme.of(context).textTheme.headlineMedium!
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
              ),
            ),
            ...restaurants.map(
              (r) => ListTile(
                title: Text(r.name),
                trailing: const BrandIcon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, r),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || place == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ReviewSheet(place),
    );
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                if (s.error != null)
                  MaterialBanner(
                    content: Text(
                      s.error!.contains('following') ||
                              s.error!.contains('social activity') ||
                              s.error!.contains('followed posts') ||
                              s.error!.contains('notification')
                          ? AppLocalizations.of(context).bizLoadError
                          : s.error!,
                    ),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          s.dismissError();
                          final id = s.profileUserId;
                          if (id != null) {
                            await s.beginProfile(
                              userId: id,
                              suggestedName: s.name,
                              provider: s.draft.provider,
                            );
                          }
                        },
                        child: Text(AppLocalizations.of(context).retry),
                      ),
                    ],
                  ),
                Expanded(
                  child: PageView(
                    controller: pages,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      HomeFeed(
                        key: homeKey,
                        onExplore: () {
                          if (s.accountKind == 'business') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const Scaffold(
                                  body: SafeArea(child: ExploreScreen()),
                                ),
                              ),
                            );
                          } else {
                            selectTab(1);
                          }
                        },
                      ),
                      s.accountKind == 'business'
                          ? const BusinessDashboard()
                          : const ExploreScreen(),
                      CreateScreen(
                        active: tab == 2,
                        onPublished: () => selectTab(4),
                      ),
                      const ActivityScreen(),
                      ProfileScreen(onSignOut: widget.onSignOut),
                    ].map((child) => _RetainedTab(child: child)).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              border: Border(
                top: BorderSide(color: Theme.of(context).colorScheme.surface),
              ),
            ),
            height: 58,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(
                  children: List.generate(5, (i) {
                    final label = [
                      'Home',
                      s.accountKind == 'business' ? 'Dashboard' : 'Explore',
                      'Create',
                      'Activity',
                      'Profile',
                    ][i];
                    final icon = [
                      Icons.home_outlined,
                      s.accountKind == 'business'
                          ? Icons.storefront_outlined
                          : Icons.explore_outlined,
                      Icons.add,
                      Icons.favorite_border,
                      Icons.person_outline,
                    ][i];
                    return Expanded(
                      child: Semantics(
                        selected: tab == i,
                        button: true,
                        label: label,
                        child: InkWell(
                          key: ValueKey('nav-$label'),
                          onTap: () => i == 2 ? createMenu() : selectTab(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (i == 2)
                                Container(
                                  width: 47,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: BrandIcon(
                                    icon,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                    size: 27,
                                  ),
                                )
                              else
                                Badge(
                                  isLabelVisible: i == 3 && s.unread > 0,
                                  smallSize: 6,
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .tertiary,
                                  child: BrandIcon(
                                    icon,
                                    color: tab == i
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                    size: 25,
                                  ),
                                ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  AppLocalizations.of(context).home,
                                  s.accountKind == 'business'
                                      ? AppLocalizations.of(context)
                                            .bizDashboard
                                      : AppLocalizations.of(context).explore,
                                  AppLocalizations.of(context).create,
                                  AppLocalizations.of(context).activity,
                                  AppLocalizations.of(context).profile,
                                ][i],
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: tab == i
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: tab == i
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeFeed extends StatefulWidget {
  const HomeFeed({super.key, required this.onExplore});
  final VoidCallback onExplore;
  @override
  State<HomeFeed> createState() => HomeFeedState();
}

class HomeFeedState extends State<HomeFeed> {
  bool following = false, refreshing = false;
  double overscroll = 0;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (refreshing) return;
    setState(() => refreshing = true);
    await SocialScope.of(context).refreshFeed();
    if (mounted) setState(() => refreshing = false);
  }

  Future<void> returnToTop() async {
    if (!scroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(0);
    } else {
      await scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final posts = following
        ? (s.cloudSocial != null ? s.followingFeed : s.posts)
              .where(
                (p) =>
                    s.following.contains(p.author) ||
                    s.followedRestaurants.contains(p.businessRestaurantId) ||
                    (p.author == 'me' || p.author == s.profileUserId),
              )
              .toList()
        : s.recommended;
    return NotificationListener<ScrollNotification>(
      onNotification: (event) {
        if (event is OverscrollNotification &&
            event.overscroll > 0 &&
            event.metrics.extentAfter == 0) {
          overscroll += event.overscroll;
        }
        if (event is ScrollEndNotification) {
          if (overscroll > 45) refresh();
          overscroll = 0;
        }
        return false;
      },
      child: CustomScrollView(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        key: const PageStorageKey('home-feed'),
        slivers: [
          IosRefreshControl(
            onRefresh: () => SocialScope.of(context).refreshFeed(),
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 12, 0),
                  child: Row(
                    children: [
                      const BrandLogo(width: 140),
                      if (refreshing)
                        const Padding(
                          padding: EdgeInsetsDirectional.only(start: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      const Spacer(),
                      IconButton(
                        tooltip: AppLocalizations.of(context).ui26,
                        onPressed: widget.onExplore,
                        icon: BrandIcon(
                          Icons.search,
                          color: Theme.of(context).colorScheme.primary,
                          size: 27,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!s.feedOnline)
                  Padding(
                    padding: EdgeInsets.fromLTRB(22, 0, 22, 8),
                    child: Text(
                      AppLocalizations.of(context).completion14,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Wrap(
                    children: [
                      for (final item in ['For you', 'Following'])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 22),
                          child: InkWell(
                            onTap: () =>
                                setState(() => following = item == 'Following'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    width: 2,
                                    color: (following == (item == 'Following'))
                                        ? Theme.of(context).colorScheme.primary
                                        : Colors.transparent,
                                  ),
                                ),
                              ),
                              child: Text(
                                discoveryLabel(context, item),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: (following == (item == 'Following'))
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
          if (posts.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  EmptyState(
                    AppLocalizations.of(context).ui40,
                    AppLocalizations.of(context).ui30,
                    icon: Icons.people_outline,
                  ),
                  TextButton(
                    onPressed: widget.onExplore,
                    child: Text(AppLocalizations.of(context).ui25),
                  ),
                ],
              ),
            ),
          SliverList.builder(
            itemCount: posts.length,
            itemBuilder: (_, i) =>
                PostCard(posts[i], key: ValueKey(posts[i].id)),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                AppLocalizations.of(context).completion41,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String query = '', category = 'All', section = 'For you';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final q = query.trim().toLowerCase();
    final posts = s.recommended
        .where(
          (p) =>
              (category == 'All' || p.category == category) &&
              ('${p.caption} ${p.category} ${placeFor(p)?.name ?? ''} ${p.location}')
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
    final places = restaurants
        .where(
          (r) =>
              (category == 'All' || r.category == category) &&
              '${r.name} ${r.cuisine}'.toLowerCase().contains(q),
        )
        .toList();
    final people = creators
        .where(
          (c) => '${c.name} ${c.handle} ${c.bio}'.toLowerCase().contains(q),
        )
        .toList();
    return ListView(
      key: const PageStorageKey('explore'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).completion25,
                style: Theme.of(context).textTheme.headlineMedium!
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context).completion26,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: search,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context).ui33,
                  prefixIcon: BrandIcon(
                    Icons.search,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: AppLocalizations.of(context).ui15,
                          onPressed: () => setState(() {
                            query = '';
                            search.clear();
                          }),
                          icon: const BrandIcon(Icons.close),
                        ),
                ),
              ),
            ],
          ),
        ),
        if (s.cloudSocial != null && section != 'Places')
          BusinessDirectory(query: query),
        CategoryStrip(
          selected: category,
          onSelect: (v) => setState(() => category = v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['For you', 'Trending', 'Places', 'Map', 'Creators']
                  .map(
                    (v) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(discoveryLabel(context, v)),
                        showCheckmark: false,
                        selected: section == v,
                        onSelected: (_) => setState(() => section = v),
                        selectedColor: Theme.of(context).colorScheme.primary,
                        labelStyle: TextStyle(
                          color: section == v
                              ? Theme.of(context).colorScheme.surface
                              : Theme.of(context).colorScheme.primary,
                        ),
                        side: BorderSide.none,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        if (section == 'For you' || section == 'Trending') ...[
          if (q.isEmpty && category == 'All') ...[
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                children: ['#Pastalovers', '#SlowMornings', '#HiddenGems']
                    .map(
                      (tag) => Padding(
                        padding: const EdgeInsetsDirectional.only(end: 16),
                        child: TextButton(
                          onPressed: () => setState(() {
                            query = tag;
                            search.text = tag;
                          }),
                          child: Text(
                            tag,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            SectionHeading(AppLocalizations.of(context).closerLook),
          ],
          PhotoGrid(
            section == 'Trending'
                ? ([...posts]..sort((a, b) => b.likes.compareTo(a.likes)))
                : posts,
          ),
          if (q.isNotEmpty && people.isNotEmpty) ...[
            const SectionHeading('People'),
            ...people.map((c) => creatorTile(s, c)),
          ],
          if (q.isNotEmpty && places.isNotEmpty) ...[
            const SectionHeading('Places'),
            ...places.map(
              (r) => ListTile(
                title: Text(r.name),
                subtitle: Text(r.cuisine),
                leading: BrandIcon(
                  Icons.place_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onTap: () => openRestaurant(context, r),
              ),
            ),
          ],
        ],
        if (section == 'Map') NearbyDemoMap(places: places),
        if (section == 'Places') ...[
          const SectionHeading('Places worth knowing'),
          if (s.cloudSocial != null)
            BusinessPlacesList(
              query: query,
              category: category,
              showEmpty: places.isEmpty,
            ),
          if (places.isEmpty && s.cloudSocial == null)
            EmptyState(
              AppLocalizations.of(context).ui48,
              AppLocalizations.of(context).ui86,
            ),
          ...places.map(
            (r) => Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              child: PlaceCard(r),
            ),
          ),
        ],
        if (section == 'Creators') ...[
          const SectionHeading('Find your food people'),
          if (people.isEmpty)
            EmptyState(
              AppLocalizations.of(context).ui46,
              AppLocalizations.of(context).ui87,
            ),
          ...people.map((c) => creatorTile(s, c)),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget creatorTile(SocialStore s, Creator c) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
    leading: Avatar(c.name, onTap: () => openCreator(context, c)),
    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text('@${c.handle}', style: const TextStyle(fontSize: 12)),
    onTap: () => openCreator(context, c),
    trailing: TextButton(
      onPressed: () => s.toggle(s.following, c.id),
      child: Text(
        s.following.contains(c.id)
            ? AppLocalizations.of(context).following
            : AppLocalizations.of(context).follow,
      ),
    ),
  );
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final list = s.activity
        .where((a) => filter == 'All' || a['type'] == filter.toLowerCase())
        .toList();
    return IosRefreshView(
      onRefresh: s.refreshLocal,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  AppLocalizations.of(context).completion5,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.1,
                  ),
                ),
              ),
              if (s.unread > 0)
                IconButton(
                  tooltip: AppLocalizations.of(context).ui41,
                  onPressed: s.markRead,
                  icon: BrandIcon(
                    Icons.done_all,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 22),
          child: Text(
            AppLocalizations.of(context).completion15,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            children: ['All', 'Likes', 'Comments', 'Followers', 'Mentions']
                .map(
                  (v) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text(discoveryLabel(context, v)),
                      selected: filter == v,
                      onSelected: (_) => setState(() => filter = v),
                      selectedColor: Theme.of(context).colorScheme.primary,
                      labelStyle: TextStyle(
                        color: filter == v
                            ? Theme.of(context).colorScheme.surface
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (list.isEmpty)
          EmptyState(
            AppLocalizations.of(context).ui101,
            AppLocalizations.of(context).completion28,
            icon: Icons.favorite_border,
          ),
        ...list.map(
          (a) => ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 12,
            ),
            leading: a['actorUid'] != null
                ? UserAvatar(
                    a['actorUid'],
                    a['actorName'] ?? 'Dishcrave',
                    onTap: () async {
                      await s.readNotification(a);
                      if (context.mounted) {
                        await openUserProfile(context, a['actorUid']);
                      }
                    },
                  )
                : const BrandIcon(Icons.check),
            title: Text(
              a['type'] == 'followers'
                  ? '${a['actorName']} ${a['targetType'] == 'restaurant' ? AppLocalizations.of(context).bizRestaurantFollower : AppLocalizations.of(context).bizNewFollower}${a['targetType'] == 'restaurant' ? ' ${a['targetName']}' : ''}'
                  : a['type'] == 'verification'
                  ? verificationActivityLabel(
                      AppLocalizations.of(context),
                      a['status'],
                    )
                  : a['type'] == 'verification_admin'
                  ? '${AppLocalizations.of(context).emailActivityAdmin} · ${a['targetName']}'
                  : a['type'] == 'mentions'
                  ? '${a['actorName']} ${AppLocalizations.of(context).bizMentionNotification} · ${a['targetName']}'
                  : a['type'] == 'reviews'
                  ? '${a['actorName']} ${AppLocalizations.of(context).bizReviewNotification} · ${a['targetName']}'
                  : a['text'] ?? '',
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((a['actorHandle'] ?? '').isNotEmpty)
                  Text('@${a['actorHandle']}'),
                if (a['createdAt'] is Timestamp)
                  RelativeTime((a['createdAt'] as Timestamp).toDate()),
              ],
            ),
            trailing: a['read'] == true
                ? null
                : BrandIcon(
                    Icons.circle,
                    color: Theme.of(context).colorScheme.tertiary,
                    size: 8,
                  ),
            onTap: () {
              if (a['type'] == 'verification_admin') {
                s.readNotification(a);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BusinessAdminScreen(),
                  ),
                );
                return;
              }
              if (a['type'] == 'verification' || a['type'] == 'reviews') {
                s.readNotification(a);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        RestaurantBusinessProfile(id: a['targetId']),
                  ),
                );
                return;
              }
              if (a['actorUid'] != null) {
                s.readNotification(a);
                openUserProfile(context, a['actorUid']);
                return;
              }
              s.markRead();
              final p = s.posts.where((p) => p.id == a['post']).firstOrNull;
              if (p != null) openPost(context, p);
            },
          ),
        ),
        if (s.cloudSocial != null && list.length >= s.notificationLimit)
          TextButton(
            onPressed: s.moreNotifications,
            child: Text(AppLocalizations.of(context).bizLoadMore),
          ),
      ],
    );
  }
}

class _RetainedTab extends StatefulWidget {
  const _RetainedTab({required this.child});
  final Widget child;
  @override
  State<_RetainedTab> createState() => _RetainedTabState();
}

class _RetainedTabState extends State<_RetainedTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
