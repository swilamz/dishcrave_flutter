import 'package:flutter/material.dart';

import 'data.dart';
import 'permissions.dart';
import 'widgets.dart';

class PermissionsIntro extends StatefulWidget {
  const PermissionsIntro({super.key, required this.onFinished});
  final Future<void> Function() onFinished;
  @override
  State<PermissionsIntro> createState() => _PermissionsIntroState();
}

class _PermissionsIntroState extends State<PermissionsIntro>
    with SingleTickerProviderStateMixin {
  final selected = <AppPermission>{};
  bool busy = false;
  String? note;
  late final bell = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    bell.addStatusListener((status) {
      if (status == AnimationStatus.completed) bell.reverse();
    });
  }

  @override
  void dispose() {
    bell.dispose();
    super.dispose();
  }

  Future<void> finish({required bool ask}) async {
    if (busy) return;
    setState(() => busy = true);
    if (ask) {
      const order = [AppPermission.notifications, AppPermission.camera];
      for (final permission in order) {
        if (!selected.contains(permission) || !mounted) continue;
        setState(() {
          note = permission == AppPermission.notifications
              ? 'Notifications first.'
              : 'Camera next.';
        });
        final access = await DishcravePermissions.instance.request(permission);
        if (access == PermissionAccess.permanent) {
          await DishcravePermissions.instance.openSettings();
        }
      }
    }
    if (!mounted) return;
    await widget.onFinished();
  }

  void toggle(AppPermission permission) {
    setState(() {
      if (!selected.add(permission)) selected.remove(permission);
    });
    if (permission == AppPermission.notifications &&
        selected.contains(permission) &&
        !MediaQuery.disableAnimationsOf(context)) {
      bell.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 360;
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 20 : 26,
                18,
                compact ? 20 : 26,
                12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLogo(width: 132),
                  const SizedBox(height: 22),
                  Text(
                    'Let\'s Make Dishcrave Even Better! 🍔✨',
                    style: heading.copyWith(
                      fontSize: compact ? 28 : 32,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(width: 72, height: 4, color: rust),
                  const SizedBox(height: 14),
                  const Text(
                    'A few little permissions help us serve up the best experience. You\'re always in control!',
                    style: TextStyle(color: muted, fontSize: 16, height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _PermissionCard(
                            permission: AppPermission.notifications,
                            icon: Icons.notifications_none,
                            title: 'Never Miss a Bite!',
                            description: 'Stay in the loop with new followers, likes, comments, foodie discoveries, and exciting updates.',
                            selected: selected.contains(
                              AppPermission.notifications,
                            ),
                            onTap: () => toggle(AppPermission.notifications),
                            iconChild: RotationTransition(
                              turns: Tween<double>(begin: 0, end: .08).animate(
                                CurvedAnimation(
                                  parent: bell,
                                  curve: Curves.easeInOut,
                                ),
                              ),
                              child: const Icon(
                                Icons.notifications_none,
                                color: cream,
                              ),
                            ),
                          ),
                          _PermissionCard(
                            permission: AppPermission.photos,
                            icon: Icons.photo_library_outlined,
                            title: 'Share Your Food Moments!',
                            description: 'Pick your favorite food photos and videos to share with the Dishcrave community. The system picker lets you choose specific items.',
                            selected: selected.contains(AppPermission.photos),
                            onTap: () => toggle(AppPermission.photos),
                          ),
                          _PermissionCard(
                            permission: AppPermission.camera,
                            icon: Icons.photo_camera_outlined,
                            title: 'Capture the Deliciousness!',
                            description: 'Snap the perfect food photo, record your dining adventures, and share your experiences instantly.',
                            selected: selected.contains(AppPermission.camera),
                            onTap: () => toggle(AppPermission.camera),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(note!, style: const TextStyle(color: teal)),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('permissions-setup'),
                      onPressed: busy ? null : () => finish(ask: true),
                      child: const Text('Let\'s Set Things Up! 🚀'),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      key: const ValueKey('permissions-later'),
                      onPressed: busy ? null : () => finish(ask: false),
                      child: const Text('Maybe Later'),
                    ),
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

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.permission,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
    this.iconChild,
  });
  final AppPermission permission;
  final IconData icon;
  final String title, description;
  final bool selected;
  final VoidCallback onTap;
  final Widget? iconChild;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: selected ? const Color(0xFFE7F1EF) : soft,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          key: ValueKey('permission-${permission.name}'),
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Semantics(
            button: true,
            toggled: selected,
            label: '$title. ${selected ? 'On' : 'Off'}. $description',
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: selected ? teal : teal.withValues(alpha: .14),
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: selected ? teal : olive,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: IconTheme(
                      data: const IconThemeData(color: cream),
                      child: iconChild ?? Icon(icon, color: cream),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: const TextStyle(color: muted, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? teal : muted,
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

class PermissionsSettings extends StatefulWidget {
  const PermissionsSettings({super.key});
  @override
  State<PermissionsSettings> createState() => _PermissionsSettingsState();
}

class _PermissionsSettingsState extends State<PermissionsSettings>
    with WidgetsBindingObserver {
  final access = <AppPermission, PermissionAccess>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final next = <AppPermission, PermissionAccess>{};
    for (final permission in AppPermission.values) {
      next[permission] = await DishcravePermissions.instance.status(permission);
    }
    if (mounted) setState(() => access.addAll(next));
  }

  String label(AppPermission permission) {
    return switch (access[permission]) {
      PermissionAccess.granted => 'Allowed',
      PermissionAccess.permanent => 'Off in Settings',
      PermissionAccess.denied => 'Not allowed',
      PermissionAccess.picker => 'System picker',
      _ => 'Not asked yet',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Each of these is optional. Dishcrave still opens if you leave them off.',
            style: TextStyle(color: muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          _row(
            AppPermission.notifications,
            'Notifications',
            'Followers, likes, comments, and new spots.',
          ),
          _row(
            AppPermission.photos,
            'Photos and videos',
            'You pick the exact photos and videos to share. Dishcrave does not ask for your whole library.',
          ),
          _row(
            AppPermission.camera,
            'Camera',
            'Used when you photograph a dish or scan a menu.',
          ),
        ],
      ),
    );
  }

  Widget _row(AppPermission permission, String title, String why) {
    final current = access[permission];
    final canOpen =
        current == PermissionAccess.permanent ||
        current == PermissionAccess.denied;
    return Card(
      color: soft,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(title),
        subtitle: Text('$why\n${label(permission)}'),
        isThreeLine: true,
        trailing: canOpen
            ? TextButton(
                onPressed: DishcravePermissions.instance.openSettings,
                child: const Text('Settings'),
              )
            : null,
      ),
    );
  }
}
