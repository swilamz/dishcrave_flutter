import 'package:flutter/material.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'permissions.dart';
import 'widgets.dart';

/// Reused for the final signup step and settings; states always come from the OS.
class PermissionsIntro extends StatefulWidget {
  const PermissionsIntro({
    super.key,
    required this.onFinished,
    this.embedded = false,
    this.onBack,
    this.service,
  });
  final Future<void> Function()? onFinished;
  final VoidCallback? onBack;
  final bool embedded;
  final DishcravePermissions? service;
  @override
  State<PermissionsIntro> createState() => _PermissionsIntroState();
}

class _PermissionsIntroState extends State<PermissionsIntro>
    with WidgetsBindingObserver {
  late final controller = PermissionController(
    widget.service ?? DishcravePermissions.instance,
  );
  bool finishing = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller.addListener(changed);
    controller.refresh();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) controller.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.removeListener(changed);
    controller.dispose();
    super.dispose();
  }

  Future<void> finish({required bool optional}) async {
    if (finishing || controller.loading || controller.requesting != null) {
      return;
    }
    setState(() {
      finishing = true;
      error = null;
    });
    try {
      await controller.refresh();
      if (!mounted || (!optional && !controller.ready)) return;
      await widget.onFinished?.call();
    } catch (_) {
      if (mounted) error = AppLocalizations.of(context).permFailure;
    } finally {
      if (mounted) setState(() => finishing = false);
    }
  }

  String status(PermissionAccess access) {
    final l = AppLocalizations.of(context);
    return switch (access) {
      PermissionAccess.granted => l.permGranted,
      PermissionAccess.limited => l.permLimited,
      PermissionAccess.provisional => l.permQuiet,
      PermissionAccess.picker => l.permPicker,
      PermissionAccess.denied => l.permDenied,
      PermissionAccess.permanent => l.permSettings,
      PermissionAccess.restricted => l.permRestricted,
      PermissionAccess.unavailable => l.permUnavailable,
      PermissionAccess.unknown => l.permUnknown,
    };
  }

  Widget row(AppPermission p, IconData icon, String title, String description) {
    final l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    final value = controller.access[p] ?? PermissionAccess.unknown;
    final requested = controller.requesting == p;
    final available =
        !controller.loading &&
        !finishing &&
        controller.requesting == null &&
        value != PermissionAccess.unavailable &&
        value != PermissionAccess.restricted;
    final selected = permissionAuthorized(value);
    // A picker is deliberately not displayed as a granted library switch.
    final picker =
        p == AppPermission.photos && value == PermissionAccess.picker;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BrandIcon(icon, color: scheme.primary, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (!picker)
                    // Keep the Material 3 switch mounted while awaiting the OS.
                    Semantics(
                      label: title,
                      child: Switch(
                        key: ValueKey('permission-${p.name}'),
                        value: selected,
                        onChanged: available
                            ? (_) => controller.request(p)
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    if (requested) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        controller.loading || requested
                            ? l.permChecking
                            : status(value),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (picker)
                TextButton.icon(
                  key: const ValueKey('permission-photos'),
                  onPressed: available ? () => controller.request(p) : null,
                  icon: const BrandIcon(Icons.photo_library_outlined, size: 20),
                  label: Text(l.permTryPicker),
                ),
              if (value == PermissionAccess.permanent || selected)
                TextButton(
                  onPressed: available ? () => controller.request(p) : null,
                  child: Text(l.permOpenSettings),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context),
        scheme = Theme.of(context).colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.embedded) ...[
          Row(
            children: [
              if (widget.onBack != null) BackButton(onPressed: widget.onBack),
              const BrandLogo(width: 132),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Text(
          l.permTitle,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(l.permDescription),
        const SizedBox(height: 22),
        row(
          AppPermission.notifications,
          Icons.notifications_none,
          l.permNotifications,
          l.permNotificationsWhy,
        ),
        row(
          AppPermission.photos,
          Icons.photo_library_outlined,
          l.permPhotos,
          l.permPhotosWhy,
        ),
        row(
          AppPermission.camera,
          Icons.camera_alt_outlined,
          l.permCamera,
          l.permCameraWhy,
        ),
        Text(
          l.permOptionalExplanation,
          style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        ),
        if (controller.error != null || error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              error ?? l.permFailure,
              style: TextStyle(color: scheme.error),
            ),
          ),
        if (widget.onFinished != null) ...[
          const SizedBox(height: 18),
          FilledButton(
            key: const ValueKey('permissions-continue'),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              disabledBackgroundColor: scheme.outlineVariant,
              disabledForegroundColor: scheme.onSurfaceVariant,
            ),
            onPressed: controller.ready && !finishing
                ? () => finish(optional: false)
                : null,
            child: Text(finishing ? l.permSaving : l.continueButton),
          ),
          TextButton(
            key: const ValueKey('permissions-optional'),
            onPressed:
                !controller.loading &&
                    controller.requesting == null &&
                    !finishing
                ? () => finish(optional: true)
                : null,
            child: Text(l.permContinueOptional),
          ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class PermissionsSettings extends StatelessWidget {
  const PermissionsSettings({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).permissions)),
    body: const PermissionsIntro(onFinished: null),
  );
}
