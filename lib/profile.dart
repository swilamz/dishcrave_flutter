import 'food_passport_screen.dart';
import 'taste_match.dart';
import 'form_layout.dart';
import 'business_profile_switcher.dart';
import 'social_connections.dart';
import 'business.dart';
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
import 'telemetry_settings.dart';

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
    final l = AppLocalizations.of(context);
    final people = creators.where((c) => s.following.contains(c.id));
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .75,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              Text(
                following ? l.following : l.followers,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (!following || people.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Text(
                    following ? l.ui30 : l.connectionNoFollowers,
                    textAlign: TextAlign.center,
                  ),
                )
              else
                for (final c in people)
                  ListTile(
                    leading: Avatar(
                      c.name,
                      onTap: () => openCreator(context, c),
                    ),
                    title: Text(c.name),
                    subtitle: Text('@${c.handle}'),
                    onTap: () {
                      Navigator.pop(sheet);
                      openCreator(context, c);
                    },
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
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
        await showProfileSwitcher(context);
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
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '@${s.handle}',
                  textDirection: TextDirection.ltr,
                  textAlign: Directionality.of(context) == TextDirection.rtl
                      ? TextAlign.right
                      : TextAlign.left,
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
          padding: const EdgeInsets.symmetric(horizontal: 16),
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
                  const SizedBox(width: 12),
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
              const SizedBox(height: 12),
              Text(
                s.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 21,
                ),
              ),
              if (s.bio.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  s.bio,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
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
              if (s.profileUserId != null) ...[
                const SizedBox(height: 12),
                const PassportLink(),
              ],
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, bounds) {
                  final colors = Theme.of(context).colorScheme;
                  const sections = ['Posts', 'Saved', 'Places'];
                  return OverflowBar(
                    alignment: MainAxisAlignment.spaceEvenly,
                    overflowAlignment: OverflowBarAlignment.center,
                    children: [
                      for (final value in sections)
                        Semantics(
                          selected: section == value,
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              minimumSize: Size(
                                (bounds.maxWidth / sections.length)
                                    .floorToDouble(),
                                48,
                              ),
                              foregroundColor: section == value
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                            onPressed: () => setState(() => section = value),
                            child: Text(
                              discoveryLabel(context, value),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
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
      body: FormViewport(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Center(child: Avatar(name.text, photo: photo, size: 92)),
              TextButton(
                onPressed: busy ? null : pick,
                child: Text(AppLocalizations.of(context).changePhoto),
              ),
              const SizedBox(height: 12),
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
                              s.handleConflict
                                  ? AppLocalizations.of(context)
                                        .setupHandleTaken(handle.text.trim())
                                  : s.error ?? "Could not save. Your changes are still here.",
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
      ),
    );
  }
}

class DishcraveSettings extends StatelessWidget {
  const DishcraveSettings({super.key});

  String _modeLabel(ThemeMode mode, AppLocalizations l) => switch (mode) {
    ThemeMode.light => l.light,
    ThemeMode.dark => l.dark,
    ThemeMode.system => l.system,
  };

  void _pick<T>(
    BuildContext context,
    String title,
    Map<T, String> options,
    T current,
    ValueChanged<T> onSelect,
  ) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Semantics(
                header: true,
                child: Text(title, style: Theme.of(sheet).textTheme.titleLarge),
              ),
            ),
            for (final option in options.entries)
              ListTile(
                selected: current == option.key,
                title: Text(option.value),
                trailing: current == option.key
                    ? Icon(
                        Icons.check,
                        color: Theme.of(sheet).colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  onSelect(option.key);
                  Navigator.pop(sheet);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final business = store.isBusinessContext;
    final closure = AccountClosureAccess.maybeOf(context);
    final l = AppLocalizations.of(context);
    final uid = store.profileUserId;
    final colors = Theme.of(context).colorScheme;
    final remote = store.remotePosts;
    final iconColor = colors.brightness == Brightness.dark
        ? Color.lerp(colors.primary, colors.onPrimary, .64)!
        : colors.primary;
    final preferences = AppPreferences.instance;
    final modes = {
      for (final mode in ThemeMode.values) mode: _modeLabel(mode, l),
    };
    const languages = {'en': 'English', 'ar': 'العربية'};

    final sections = <Widget>[
      _SettingsSection(
        title: l.account,
        children: [
          if (business)
            _SettingsRow(
              icon: Icons.business_center_outlined,
              title: l.ownerAccountHint,
            )
          else
            _SettingsRow(
              icon: Icons.person_outline,
              title: l.editProfile,
              detail: l.accountInfo,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const EditProfileScreen(),
                ),
              ),
            ),
        ],
      ),
      _SettingsSection(
        title: l.preferences,
        children: [
          _SettingsRow(
            icon: Icons.language,
            title: l.language,
            detail: languages[Localizations.localeOf(context).languageCode],
            onTap: () => _pick(
              context,
              l.language,
              languages,
              preferences.locale.languageCode,
              preferences.setLocale,
            ),
          ),
          _SettingsRow(
            icon: Icons.contrast,
            title: l.appearance,
            detail: modes[preferences.mode],
            onTap: () => _pick(
              context,
              l.appearance,
              modes,
              preferences.mode,
              preferences.setMode,
            ),
          ),
          _SettingsRow(
            icon: Icons.notifications_none,
            title: l.notifications,
            detail: l.ui31,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const NotificationPreferencesScreen(),
              ),
            ),
          ),
        ],
      ),
      _SettingsSection(
        title: l.privacy,
        children: [
          _SettingsRow(icon: Icons.lock_outline, title: l.privacyInfo),
          if (!business && uid != null && remote != null)
            TasteSetting(key: ValueKey((uid, store.accountSessionVersion))),
          if (uid != null && store.cloudSocial != null)
            _SettingsRow(
              icon: Icons.block_outlined,
              title: l.safetyBlockedAccounts,
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BlockedAccountsScreen(viewerUid: uid),
                ),
              ),
            ),
          _SettingsRow(
            icon: Icons.privacy_tip_outlined,
            title: l.permissions,
            detail: l.ui9,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const PermissionsSettings(),
              ),
            ),
          ),
          const TelemetrySettingsLink(),
        ],
      ),
      if (store.cloudSocial != null && uid != null)
        FutureBuilder<IdTokenResult>(
          key: ValueKey(uid),
          future: FirebaseAuth.instance.currentUser?.getIdTokenResult(true),
          builder: (context, snapshot) {
            final claims = snapshot.data?.claims;
            final admin = claims?['admin'] == true;
            final moderate =
                snapshot.data?.token != null &&
                (admin || claims?['moderator'] == true);
            if (!admin && (!moderate || remote == null)) {
              return const SizedBox.shrink();
            }
            return _SettingsSection(
              title: l.settingsAdminTools,
              children: [
                if (admin)
                  _SettingsRow(
                    icon: Icons.verified_user_outlined,
                    title: l.bizAdmin,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const BusinessAdminScreen(),
                      ),
                    ),
                  ),
                if (moderate && remote != null)
                  _SettingsRow(
                    icon: Icons.flag_outlined,
                    title: l.modQueue,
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
      if (closure != null && uid != null && !store.previewSession)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _SettingsRow(
            icon: Icons.delete_outline,
            title: l.closureDeleteAccount,
            color: colors.error,
            onTap: () => closure.open(context, uid),
          ),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(color: iconColor),
        title: Text(l.settings),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListTileTheme.merge(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              minVerticalPadding: 10,
              minTileHeight: 56,
              titleAlignment: ListTileTitleAlignment.center,
              horizontalTitleGap: 12,
              minLeadingWidth: 24,
              iconColor: iconColor,
              titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
                height: 1.3,
              ),
              subtitleTextStyle: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                    color: colors.onSurfaceVariant,
                  ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                children: sections,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: ListTileTheme.of(context).iconColor,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .1,
                ),
              ),
            ),
          ),
          Divider(height: 1, color: colors.outlineVariant),
          ...children,
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.detail,
    this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = ListTileTheme.of(context);
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, size: 22, color: color ?? theme.iconColor),
      title: Text(
        title,
        style: onTap == null
            ? theme.subtitleTextStyle
            : theme.titleTextStyle?.copyWith(color: color ?? colors.onSurface),
      ),
      subtitle: detail == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(detail!),
            ),
      trailing: onTap == null
          ? null
          : Icon(
              Icons.chevron_right,
              size: 20,
              color: color ?? colors.onSurfaceVariant,
            ),
      onTap: onTap,
    );
  }
}
