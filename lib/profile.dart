import 'social_connections.dart';
import 'business.dart';
import 'restaurant_logo.dart';
import 'restaurant_profile_repository.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'brand_icons.dart';
import 'blocking_ui.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';
import 'app_preferences.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'permissions_intro.dart';
import 'profile_setup.dart';
import 'profile_post_grid.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'post_widgets.dart';
import 'composer.dart';
import 'ios_refresh.dart';
import 'moderation_console.dart';
import 'account_closure.dart';

Future<void> openCreator(BuildContext context, Creator creator) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('@${creator.handle}')),
          body: CreatorProfile(creator),
        ),
      ),
    );

class CreatorProfile extends StatelessWidget {
  const CreatorProfile(this.creator, {super.key});
  final Creator creator;
  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final posts = s.posts.where((p) => p.author == creator.id).toList();
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            children: [
              Avatar(creator.name, size: 86),
              const SizedBox(height: 16),
              Text(
                creator.name,
                style: Theme.of(context).textTheme.headlineMedium!
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
              ),
              const SizedBox(height: 8),
              Text(
                creator.bio,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${posts.length} food stories · Sample creator',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => s.toggle(s.following, creator.id),
                child: Text(
                  s.following.contains(creator.id)
                      ? AppLocalizations.of(context).following
                      : AppLocalizations.of(context).follow,
                ),
              ),
            ],
          ),
        ),
        PhotoGrid(posts),
      ],
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    this.onSignOut,
    this.onDashboard,
    this.restaurantProfiles,
  });
  final Future<void> Function()? onSignOut;
  final VoidCallback? onDashboard;
  final RestaurantProfileRepository? restaurantProfiles;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String section = 'Posts';
  final _postGrid = GlobalKey<ProfilePostGridState>();
  String? _countUid;
  Future<int>? _postCount;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    final uid = store.isBusinessContext ? null : store.profileUserId;
    if (_countUid == uid) return;
    _countUid = uid;
    _postCount = uid == null ? null : store.remotePosts?.personalPostCount(uid);
  }

  void connections(bool following) {
    final s = SocialScope.of(context);
    if (s.cloudSocial != null && s.profileUserId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ConnectionsScreen(uid: s.profileUserId!, following: following),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: 360,
          child: Column(
            children: [
              Text(
                following
                    ? AppLocalizations.of(context).following
                    : 'Followers',
                style: Theme.of(context).textTheme.headlineMedium!
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
              ),
              Expanded(
                child: !following || s.following.isEmpty
                    ? EmptyState(
                        following
                            ? 'Find your food people'
                            : 'Your community starts here',
                        following ? 'Follow a creator from Home or Explore.' : 'Online followers will appear when community services are connected.',
                      )
                    : ListView(
                        children: creators
                            .where((c) => s.following.contains(c.id))
                            .map(
                              (c) => ListTile(
                                leading: Avatar(
                                  c.name,
                                  onTap: () => openCreator(context, c),
                                ),
                                title: Text(c.name),
                                subtitle: Text('@${c.handle}'),
                                onTap: () {
                                  Navigator.pop(context);
                                  openCreator(context, c);
                                },
                              ),
                            )
                            .toList(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openProfileMenu(BuildContext context, SocialStore s) async {
    final l = AppLocalizations.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _menuRow(
                  sheetContext,
                  'settings',
                  Icons.settings_outlined,
                  l.settings,
                ),
                if (s.activeBusiness != null)
                  _menuRow(
                    sheetContext,
                    'edit-restaurant',
                    Icons.storefront_outlined,
                    l.bizEdit,
                  )
                else if (!s.isBusinessContext)
                  _menuRow(
                    sheetContext,
                    'edit',
                    Icons.person_outline,
                    l.editProfile,
                  ),
                if (s.managedBusinesses.isNotEmpty &&
                    (s.accountKind != 'business' ||
                        s.managedBusinesses.length > 1))
                  _menuRow(
                    sheetContext,
                    'switch',
                    Icons.swap_horiz,
                    l.ownerSwitchProfile,
                  ),
                _menuRow(sheetContext, 'intro', Icons.replay, l.replayIntro),
                const Divider(height: 18),
                if (widget.onSignOut != null)
                  _menuRow(
                    sheetContext,
                    'signout',
                    Icons.logout,
                    l.logout,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'settings':
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const DishcraveSettings()),
        );
      case 'edit':
        if (!s.isBusinessContext) {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const EditProfileScreen()),
          );
        }
      case 'edit-restaurant':
        if (s.activeBusiness case final restaurant?) {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => EditRestaurantScreen(
                id: restaurant.id,
                data: restaurant.values,
              ),
            ),
          );
        }
      case 'switch':
        await _openProfileSwitcher(context, s);
      case 'intro':
        await s.resetOnboarding();
      case 'signout':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(AppLocalizations.of(context).ui74),
            content: Text(AppLocalizations.of(context).ui97),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(AppLocalizations.of(context).ui77),
              ),
              TextButton(
                key: const ValueKey('confirm-sign-out'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(
                  AppLocalizations.of(context).logout,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                ),
              ),
            ],
          ),
        );
        if (context.mounted && confirmed == true) {
          await widget.onSignOut?.call();
        }
    }
  }

  Future<void> _openProfileSwitcher(BuildContext context, SocialStore s) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) {
          final store = SocialScope.of(sheetContext);
          final l = AppLocalizations.of(sheetContext);
          void choose(String? restaurantId) {
            store.selectBusiness(restaurantId);
            Navigator.pop(sheetContext);
          }

          return SafeArea(
            top: false,
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                if (s.accountKind != 'business')
                  ListTile(
                    leading: const BrandIcon(Icons.person_outline),
                    title: Text(l.ownerCustomerProfile),
                    trailing: store.isBusinessContext
                        ? null
                        : const BrandIcon(Icons.check),
                    onTap: () => choose(null),
                  ),
                for (final restaurant in store.managedBusinesses)
                  ListTile(
                    leading: RestaurantLogo(
                      restaurant,
                      size: 44,
                      radius: 12,
                      decodeWidth: 132,
                    ),
                    title: Text(restaurant.name),
                    trailing: store.activeBusiness?.id == restaurant.id
                        ? const BrandIcon(Icons.check)
                        : null,
                    onTap: () => choose(restaurant.id),
                  ),
              ],
            ),
          );
        },
      );

  Widget _menuRow(
    BuildContext sheetContext,
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return ListTile(
      key: ValueKey('menu-$value'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: BrandIcon(icon, color: color),
      title: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      onTap: () => Navigator.pop(sheetContext, value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final menu = IconButton(
      key: const ValueKey('profile-menu'),
      tooltip: AppLocalizations.of(context).ui58,
      onPressed: () => _openProfileMenu(context, s),
      icon: BrandIcon(
        Icons.more_horiz,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
    if (s.isBusinessContext) {
      final active = s.activeBusiness;
      if (active != null) {
        return RestaurantBusinessProfile(
          key: ValueKey(active.id),
          id: active.id,
          repository: widget.restaurantProfiles,
          actions: [menu],
          dashboardAction: widget.onDashboard,
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(AppLocalizations.of(context).bizProfile),
          actions: [menu],
        ),
        body: const BusinessDashboard(),
      );
    }
    return IosRefreshView(
      onRefresh: () async {
        if (s.remotePosts == null) {
          await s.refreshLocal();
        } else {
          if (_countUid case final uid?) {
            setState(() => _postCount = s.remotePosts?.personalPostCount(uid));
          }
          await _postGrid.currentState?.refresh();
        }
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '@${s.handle}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ),
              menu,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  s.remotePosts != null && s.profileUserId != null
                      ? UserAvatar(
                          s.profileUserId!,
                          s.name,
                          size: 82,
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const EditProfileScreen(),
                            ),
                          ),
                        )
                      : Avatar(
                          s.name,
                          photo: s.avatar,
                          size: 82,
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const EditProfileScreen(),
                            ),
                          ),
                        ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                          child: _postCount == null
                              ? stat('${s.ownPosts.length}', 'Posts', null)
                              : FutureBuilder<int>(
                                  future: _postCount,
                                  builder: (context, snapshot) => stat(
                                    snapshot.data?.toString() ?? '—',
                                    'Posts',
                                    null,
                                  ),
                                ),
                        ),
                        Expanded(
                          child: stat(
                            '${s.followerCount}',
                            'Followers',
                            () => connections(false),
                          ),
                        ),
                        Expanded(
                          child: stat(
                            '${s.following.length + s.followedRestaurants.length}',
                            'Following',
                            () => connections(true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                s.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.bio,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (s.profileComplete) ...[
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context).completion86,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppLocalizations.of(context).completion89,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            height: 1.4,
                            fontSize: 13,
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const ProfilePreferencesScreen(),
                              ),
                            ),
                            child: Text(
                              AppLocalizations.of(context).completion87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const EditProfileScreen(),
                    ),
                  ),
                  child: Text(AppLocalizations.of(context).editProfile),
                ),
              ),
              const SizedBox(height: 10),
              const SizedBox(height: 20),
              Row(
                children: ['Posts', 'Saved', 'Places']
                    .map(
                      (v) => Expanded(
                        child: TextButton(
                          onPressed: () => setState(() => section = v),
                          child: Text(
                            discoveryLabel(context, v),
                            style: TextStyle(
                              color: section == v
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              fontWeight: section == v
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const Divider(height: 12),
            ],
          ),
        ),
        if (section == 'Posts')
          if (s.remotePosts case final repository? when s.profileUserId != null)
            ProfilePostGrid(
              key: _postGrid,
              repository: repository,
              uid: s.profileUserId!,
              onPostDeleted: () {
                if (_countUid case final uid?) {
                  setState(
                    () => _postCount = repository.personalPostCount(uid),
                  );
                }
              },
            )
          else if (s.ownPosts.isEmpty)
            EmptyState(
              AppLocalizations.of(context).ui100,
              AppLocalizations.of(context).ui82,
              icon: Icons.camera_alt_outlined,
            )
          else
            PhotoGrid(s.ownPosts),
        if (section == 'Saved')
          if (s.remotePosts case final repository? when s.profileUserId != null)
            ProfilePostGrid(
              key: _postGrid,
              repository: repository,
              uid: s.profileUserId!,
              saved: true,
            )
          else
            PhotoGrid(
              s.posts.where((p) => s.savedPosts.contains(p.id)).toList(),
            ),
        if (section == 'Places' && s.cloudSocial != null)
          const SavedBusinessPlaces(),
      ],
    );
  }

  Widget stat(String value, String label, VoidCallback? tap) => InkWell(
    onTap: tap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              discoveryLabel(context, label),
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final form = GlobalKey<FormState>();
  late TextEditingController name, handle, bio;
  String photo = '';
  bool initialized = false, busy = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      final s = SocialScope.of(context);
      name = TextEditingController(text: s.name);
      handle = TextEditingController(text: s.handle);
      bio = TextEditingController(text: s.bio);
      photo = s.avatar;
      initialized = true;
    }
  }

  @override
  void dispose() {
    name.dispose();
    handle.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    setState(() => busy = true);
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (f != null) {
        final p = await keepMedia(f);
        if (mounted) setState(() => photo = p);
      }
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).completion17);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    if (s.isBusinessContext) return const ProfileScreen();
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).editProfile)),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(child: Avatar(name.text, photo: photo, size: 92)),
            TextButton(
              onPressed: busy ? null : pick,
              child: Text(AppLocalizations.of(context).changePhoto),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: name,
              maxLength: 40,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).name,
              ),
              validator: (v) => v!.trim().isEmpty
                  ? AppLocalizations.of(context).option63
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: handle,
              maxLength: 24,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).username,
              ),
              validator: (v) =>
                  RegExp(r'^[a-zA-Z0-9_.]{3,24}$').hasMatch(v ?? '')
                  ? null
                  : AppLocalizations.of(context).option69,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: bio,
              maxLines: 3,
              maxLength: 160,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).bio,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context).ui91,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context).completion48,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            Wrap(
              spacing: 8,
              children:
                  ['Pasta', 'Pizza', 'Burgers', 'Sushi', 'Dessert', 'Coffee']
                      .map(
                        (c) => FilterChip(
                          label: Text(categoryLabel(context, c)),
                          selected: s.interests.contains(c),
                          onSelected: (_) => s.toggle(s.interests, c),
                        ),
                      )
                      .toList(),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (form.currentState!.validate()) {
                        setState(() => busy = true);
                        final saved = await s.updateProfile(
                          name.text,
                          handle.text,
                          bio.text,
                          photo,
                        );
                        if (!context.mounted) return;
                        setState(() => busy = false);
                        if (saved) {
                          Navigator.pop(context);
                        } else {
                          notice(
                            context,
                            s.error ??
                                "Could not save. Your changes are still here.",
                          );
                        }
                      }
                    },
              child: Text(
                busy
                    ? AppLocalizations.of(context).saving
                    : AppLocalizations.of(context).saveChanges,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DishcraveSettings extends StatelessWidget {
  const DishcraveSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final business = store.isBusinessContext;
    final closure = AccountClosureAccess.maybeOf(context);
    final l = AppLocalizations.of(context);
    final uid = store.profileUserId;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).settings)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          FutureBuilder<IdTokenResult>(
            future: store.cloudSocial == null
                ? null
                : FirebaseAuth.instance.currentUser?.getIdTokenResult(true),
            builder: (context, snapshot) {
              final claims = snapshot.data?.claims;
              final l = AppLocalizations.of(context);
              final remote = store.remotePosts;
              final uid = store.profileUserId;
              return Column(
                children: [
                  if (claims?['admin'] == true)
                    ListTile(
                      leading: const BrandIcon(Icons.verified_user_outlined),
                      title: Text(l.bizAdmin),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const BusinessAdminScreen(),
                        ),
                      ),
                    ),
                  if (remote != null &&
                      uid != null &&
                      snapshot.data?.token != null &&
                      (claims?['moderator'] == true ||
                          claims?['admin'] == true))
                    ListTile(
                      leading: const BrandIcon(Icons.flag_outlined),
                      title: Text(l.modQueue),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ModerationConsole(
                            media: remote.media,
                            viewerUid: uid,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (store.profileUserId case final uid?
              when store.cloudSocial != null)
            ListTile(
              leading: const BrandIcon(Icons.block_outlined),
              title: Text(AppLocalizations.of(context).safetyBlockedAccounts),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BlockedAccountsScreen(viewerUid: uid),
                ),
              ),
            ),
          if (!business)
            ListTile(
              leading: const BrandIcon(Icons.person_outline),
              title: Text(AppLocalizations.of(context).editProfile),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const EditProfileScreen(),
                ),
              ),
            ),

          Text(
            AppLocalizations.of(context).preferences,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          ListTile(
            leading: const BrandIcon(Icons.language),
            title: Text(AppLocalizations.of(context).language),
            subtitle: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'العربية'
                  : 'English',
            ),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              builder: (c) => SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final lang in ['en', 'ar'])
                      ListTile(
                        title: Text(lang == 'en' ? 'English' : 'العربية'),
                        trailing:
                            AppPreferences.instance.locale.languageCode == lang
                            ? const BrandIcon(Icons.check)
                            : null,
                        onTap: () {
                          AppPreferences.instance.setLocale(lang);
                          Navigator.pop(c);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          ListTile(
            leading: const BrandIcon(Icons.contrast),
            title: Text(AppLocalizations.of(context).appearance),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              useSafeArea: true,
              builder: (c) => SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final mode in ThemeMode.values)
                      ListTile(
                        title: Text(switch (mode) {
                          ThemeMode.light => AppLocalizations.of(c).light,
                          ThemeMode.dark => AppLocalizations.of(c).dark,
                          ThemeMode.system => AppLocalizations.of(c).system,
                        }),
                        trailing: AppPreferences.instance.mode == mode
                            ? const BrandIcon(Icons.check)
                            : null,
                        onTap: () {
                          AppPreferences.instance.setMode(mode);
                          Navigator.pop(c);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),

          Text(
            business
                ? AppLocalizations.of(context).ownerAccountHint
                : AppLocalizations.of(context).accountInfo,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: BrandIcon(
              Icons.notifications_none,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(AppLocalizations.of(context).notifications),
            subtitle: Text(AppLocalizations.of(context).ui31),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const NotificationPreferencesScreen(),
              ),
            ),
          ),
          ListTile(
            leading: BrandIcon(
              Icons.privacy_tip_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(AppLocalizations.of(context).permissions),
            subtitle: Text(AppLocalizations.of(context).ui9),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const PermissionsSettings(),
              ),
            ),
          ),
          ListTile(
            leading: BrandIcon(
              Icons.lock_outline,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(AppLocalizations.of(context).privacy),
            subtitle: Text(AppLocalizations.of(context).privacyInfo),
            isThreeLine: true,
          ),
          if (closure != null && uid != null && !store.previewSession) ...[
            const SizedBox(height: 8),
            const Divider(),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(l.closureDeleteAccount),
              onTap: () => closure.open(context, uid),
            ),
          ],
        ],
      ),
    );
  }
}
