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
                    content: Text(s.error!),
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
                        child: const Text('Retry'),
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
                        onExplore: () => selectTab(1),
                      ),
                      const ExploreScreen(),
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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            color: cream,
            border: Border(top: BorderSide(color: teal.withValues(alpha: .1))),
          ),
          height: 58,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(
                children: List.generate(5, (i) {
                  final label = [
                    'Home',
                    'Explore',
                    'Create',
                    'Activity',
                    'Profile',
                  ][i];
                  final icon = [
                    Icons.home_outlined,
                    Icons.explore_outlined,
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
                        onTap: () => selectTab(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (i == 2)
                              Container(
                                width: 47,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: teal,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(icon, color: cream, size: 27),
                              )
                            else
                              Badge(
                                isLabelVisible: i == 3 && s.unread > 0,
                                smallSize: 6,
                                backgroundColor: rust,
                                child: Icon(
                                  icon,
                                  color: tab == i ? teal : muted,
                                  size: 25,
                                ),
                              ),
                            const SizedBox(height: 3),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: tab == i
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: tab == i ? teal : muted,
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
        ? s.posts
              .where((p) => s.following.contains(p.author) || p.author == 'me')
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
                          padding: EdgeInsets.only(left: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Discover food',
                        onPressed: widget.onExplore,
                        icon: const Icon(Icons.search, color: teal, size: 27),
                      ),
                    ],
                  ),
                ),
                if (!s.feedOnline)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(22, 0, 22, 8),
                    child: Text(
                      'Community posts are not online yet. Stories you publish stay on this phone.',
                      style: TextStyle(color: muted, height: 1.35),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Wrap(
                    children: [
                      for (final item in ['For you', 'Following'])
                        Padding(
                          padding: const EdgeInsets.only(right: 22),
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
                                        ? teal
                                        : Colors.transparent,
                                  ),
                                ),
                              ),
                              child: Text(
                                item,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: (following == (item == 'Following'))
                                      ? teal
                                      : muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 17, 22, 6),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'A little inspiration for your table.',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: soft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Preview',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (posts.isEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  const EmptyState(
                    'Make this feed your own',
                    'Follow a few creators to see their food stories here.',
                    icon: Icons.people_outline,
                  ),
                  TextButton(
                    onPressed: widget.onExplore,
                    child: const Text('Discover creators'),
                  ),
                ],
              ),
            ),
          SliverList.builder(
            itemCount: posts.length,
            itemBuilder: (_, i) =>
                PostCard(posts[i], key: ValueKey(posts[i].id)),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'Swipe up here for a fresh mix of trending and recent stories.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 12),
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
              const Text('Follow your appetite.', style: heading),
              const SizedBox(height: 8),
              const Text(
                'Good taste takes you places.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: search,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  hintText: 'Food, people, places…',
                  prefixIcon: const Icon(Icons.search, color: teal),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () => setState(() {
                            query = '';
                            search.clear();
                          }),
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ],
          ),
        ),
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
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(v),
                        showCheckmark: false,
                        selected: section == v,
                        onSelected: (_) => setState(() => section = v),
                        selectedColor: teal,
                        labelStyle: TextStyle(
                          color: section == v ? cream : teal,
                        ),
                        side: BorderSide.none,
                        backgroundColor: soft,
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
                        padding: const EdgeInsets.only(right: 16),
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
            const SectionHeading('Worth a closer look'),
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
                leading: const Icon(Icons.place_outlined, color: teal),
                onTap: () => openRestaurant(context, r),
              ),
            ),
          ],
        ],
        if (section == 'Map') NearbyDemoMap(places: places),
        if (section == 'Places') ...[
          const SectionHeading('Places worth knowing'),
          if (places.isEmpty)
            const EmptyState(
              'No places found',
              'Try a different cuisine or clear your search.',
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
            const EmptyState(
              'No creators found',
              'Try another name or username.',
            ),
          ...people.map((c) => creatorTile(s, c)),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget creatorTile(SocialStore s, Creator c) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
    leading: Avatar(c.name),
    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text('@${c.handle}', style: const TextStyle(fontSize: 12)),
    onTap: () => openCreator(context, c),
    trailing: TextButton(
      onPressed: () => s.toggle(s.following, c.id),
      child: Text(s.following.contains(c.id) ? 'Following' : 'Follow'),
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
              const Expanded(child: Text('Around your table.', style: heading)),
              if (s.unread > 0)
                IconButton(
                  tooltip: 'Mark all read',
                  onPressed: s.markRead,
                  icon: const Icon(Icons.done_all, color: teal),
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 22),
          child: Text(
            'Conversations, connections, and little moments.',
            style: TextStyle(color: muted),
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
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      showCheckmark: false,
                      label: Text(v),
                      selected: filter == v,
                      onSelected: (_) => setState(() => filter = v),
                      selectedColor: teal,
                      labelStyle: TextStyle(color: filter == v ? cream : teal),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        if (list.isEmpty)
          const EmptyState(
            'A little quiet, for now',
            'Likes, comments, follows and mentions will arrive here when the community is connected. Your local publishing updates appear under All.',
            icon: Icons.favorite_border,
          ),
        ...list.map(
          (a) => ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 22,
              vertical: 12,
            ),
            leading: const CircleAvatar(
              backgroundColor: teal,
              child: Icon(Icons.check, color: cream),
            ),
            title: Text(a['text']),
            subtitle: const Text('On this phone'),
            trailing: a['read'] == true
                ? null
                : const Icon(Icons.circle, color: rust, size: 8),
            onTap: () {
              s.markRead();
              final p = s.posts.where((p) => p.id == a['post']).firstOrNull;
              if (p != null) openPost(context, p);
            },
          ),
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
