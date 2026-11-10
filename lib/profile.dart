import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'data.dart';
import 'permissions_intro.dart';
import 'profile_setup.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'post_widgets.dart';
import 'discovery.dart';
import 'menu_scanner.dart';
import 'composer.dart';
import 'ios_refresh.dart';

void openCreator(BuildContext context, Creator creator) => Navigator.push(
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
              Text(creator.name, style: heading),
              const SizedBox(height: 8),
              Text(
                creator.bio,
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted, height: 1.5),
              ),
              const SizedBox(height: 10),
              Text(
                '${posts.length} food stories · Sample creator',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => s.toggle(s.following, creator.id),
                child: Text(
                  s.following.contains(creator.id) ? 'Following' : 'Follow',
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
  const ProfileScreen({super.key, required this.onSignOut});
  final Future<void> Function() onSignOut;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String section = 'Posts';
  void connections(bool following) {
    final s = SocialScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SizedBox(
          height: 360,
          child: Column(
            children: [
              Text(following ? 'Following' : 'Followers', style: heading),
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
                                leading: Avatar(c.name),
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

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    return IosRefreshView(
      onRefresh: s.refreshLocal,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '@${s.handle}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Profile settings',
                onSelected: (v) async {
                  if (v == 'logout') {
                    await widget.onSignOut();
                  } else if (v == 'onboarding') {
                    await s.resetOnboarding();
                  } else if (v == 'permissions') {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const PermissionsSettings(),
                      ),
                    );
                  } else if (v == 'scanner') {
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const MenuScannerScreen(),
                      ),
                    );
                  } else {
                    showDialog<void>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Your local preview'),
                        content: const Text(
                          'Your posts, profile, saves and interactions stay on this device. Online accounts, uploads and community notifications require a backend. The discovery collection contains fictional creators and sample places.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Got it'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'permissions',
                    child: Text('Permissions'),
                  ),
                  const PopupMenuItem(
                    value: 'scanner',
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome, size: 18, color: teal),
                        SizedBox(width: 10),
                        Text('AI Menu Scanner'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'about',
                    child: Text('About this preview'),
                  ),
                  const PopupMenuItem(
                    value: 'onboarding',
                    child: Text('Replay introduction'),
                  ),
                  const PopupMenuItem(value: 'logout', child: Text('Sign out')),
                ],
              ),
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
                  Avatar(s.name, photo: s.avatar, size: 82),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                          child: stat('${s.ownPosts.length}', 'Posts', null),
                        ),
                        Expanded(
                          child: stat(
                            '0',
                            'Followers',
                            () => connections(false),
                          ),
                        ),
                        Expanded(
                          child: stat(
                            '${s.following.length}',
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
              Text(s.bio, style: const TextStyle(color: muted, height: 1.5)),
              if (s.profileComplete) ...[
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: soft,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.accountKind == 'business'
                              ? 'Business'
                              : 'Food critic',
                          style: const TextStyle(
                            color: teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.accountKind == 'business'
                              ? 'Hosted by ${s.draft.displayName.isEmpty ? s.name : s.draft.displayName}. Saved on this device, and not marked verified.'
                              : 'Your taste notes stay on this device and can be edited any time.',
                          style: const TextStyle(
                            color: muted,
                            height: 1.4,
                            fontSize: 13,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const ProfilePreferencesScreen(),
                              ),
                            ),
                            child: Text(
                              s.accountKind == 'business'
                                  ? 'Edit business details'
                                  : 'Edit food personality',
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
                  child: const Text('Edit profile'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: soft,
                    foregroundColor: teal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const MenuScannerScreen(),
                    ),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Scan Menu with AI · For Owners',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: ['Posts', 'Saved', 'Places']
                    .map(
                      (v) => Expanded(
                        child: TextButton(
                          onPressed: () => setState(() => section = v),
                          child: Text(
                            v,
                            style: TextStyle(
                              color: section == v ? teal : muted,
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
          s.ownPosts.isEmpty
              ? const EmptyState(
                  'Your table, your stories',
                  'Tap Create to share your first food photo or video.',
                  icon: Icons.camera_alt_outlined,
                )
              : PhotoGrid(s.ownPosts),
        if (section == 'Saved')
          PhotoGrid(s.posts.where((p) => s.savedPosts.contains(p.id)).toList()),
        if (section == 'Places')
          s.savedRestaurants.isEmpty
              ? const EmptyState(
                  'Keep the good places close',
                  'Save a restaurant while you explore.',
                )
              : Padding(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 20,
                    children: restaurants
                        .where((r) => s.savedRestaurants.contains(r.id))
                        .map((r) => PlaceCard(r))
                        .toList(),
                  ),
                ),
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
              label,
              style: const TextStyle(fontSize: 11, color: muted),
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
        notice(
          context,
          'Could not open your photo library. Check access in Settings.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(child: Avatar(name.text, photo: photo, size: 92)),
            TextButton(
              onPressed: busy ? null : pick,
              child: const Text('Change photo'),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: name,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (v) => v!.trim().isEmpty ? 'Enter your name.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: handle,
              maxLength: 24,
              decoration: const InputDecoration(labelText: 'Username'),
              validator: (v) =>
                  RegExp(r'^[a-zA-Z0-9_.]{3,24}$').hasMatch(v ?? '')
                  ? null
                  : 'Use 3–24 letters, numbers, dots or underscores.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: bio,
              maxLines: 3,
              maxLength: 160,
              decoration: const InputDecoration(labelText: 'Bio'),
            ),
            const SizedBox(height: 12),
            const Text(
              'What do you love?',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your choices shape the For you feed.',
              style: TextStyle(color: muted, fontSize: 13),
            ),
            Wrap(
              spacing: 8,
              children:
                  ['Pasta', 'Pizza', 'Burgers', 'Sushi', 'Dessert', 'Coffee']
                      .map(
                        (c) => FilterChip(
                          label: Text(c),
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
                  : () {
                      if (form.currentState!.validate()) {
                        s.updateProfile(
                          name.text,
                          handle.text,
                          bio.text,
                          photo,
                        );
                        Navigator.pop(context);
                      }
                    },
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
