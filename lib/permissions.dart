import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

enum AppPermission { notifications, photos, camera }

enum PermissionAccess {
  unknown,
  granted,
  denied,
  permanent,
  restricted,
  limited,
  provisional,
  unavailable,
  picker,
}

abstract class DishcravePermissions {
  static DishcravePermissions instance = ChannelDishcravePermissions();
  Future<PermissionAccess> status(AppPermission permission);
  Future<PermissionAccess> request(AppPermission permission);
  Future<void> openSettings();
}

/// The OS is authoritative. No grant or denial is inferred from stored tap counts.
class ChannelDishcravePermissions implements DishcravePermissions {
  static const channel = MethodChannel('dishcrave/permissions');
  @override
  Future<PermissionAccess> status(AppPermission permission) async =>
      _parse(await _invoke('status', permission));

  @override
  Future<PermissionAccess> request(AppPermission permission) async {
    if (permission == AppPermission.photos) {
      // PHPicker/Android picker grants access to selected items, never the library.
      // Selection is a local preview exercise; nothing is uploaded or persisted.
      await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      return status(permission);
    }
    final current = await status(permission);
    if (permissionAuthorized(current) ||
        current == PermissionAccess.permanent ||
        current == PermissionAccess.restricted ||
        current == PermissionAccess.unavailable) {
      return current;
    }
    await _invoke('request', permission);
    return status(permission);
  }

  @override
  Future<void> openSettings() => channel.invokeMethod<void>('openSettings');

  Future<String?> _invoke(String method, AppPermission permission) async {
    try {
      return await channel.invokeMethod<String>(method, {
        'kind': permission.name,
      });
    } on MissingPluginException {
      return 'unavailable';
    }
  }

  PermissionAccess _parse(String? value) => PermissionAccess.values.firstWhere(
    (v) => v.name == value,
    orElse: () => PermissionAccess.unknown,
  );
}

bool permissionAuthorized(PermissionAccess value) =>
    value == PermissionAccess.granted ||
    value == PermissionAccess.limited ||
    value == PermissionAccess.provisional;

/// Pure, testable strict authorization gate. Picker readiness is a separate
/// capability, not a fabricated photo-library grant.
bool allPermissionsAuthorized(Map<AppPermission, PermissionAccess> access) =>
    AppPermission.values.every(
      (p) => permissionAuthorized(access[p] ?? PermissionAccess.unknown),
    );

class PermissionController extends ChangeNotifier {
  PermissionController(this.service);
  final DishcravePermissions service;
  final Map<AppPermission, PermissionAccess> _access = {};
  Map<AppPermission, PermissionAccess> get access => Map.unmodifiable(_access);
  AppPermission? requesting;
  bool loading = true, _disposed = false;
  String? error;
  Future<void>? _refreshing;
  bool get ready =>
      !loading &&
      requesting == null &&
      AppPermission.values.every(
        (p) =>
            permissionAuthorized(_access[p] ?? PermissionAccess.unknown) ||
            (p == AppPermission.photos &&
                _access[p] == PermissionAccess.picker),
      );
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() =>
      _refreshing ??= _load().whenComplete(() => _refreshing = null);
  Future<void> _load() async {
    try {
      final next = <AppPermission, PermissionAccess>{};
      for (final p in AppPermission.values) {
        next[p] = await service.status(p);
      }
      if (!_disposed) {
        _access
          ..clear()
          ..addAll(next);
        error = null;
      }
    } catch (_) {
      if (!_disposed) {
        _access.clear();
        error = 'status';
      }
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> request(AppPermission p) async {
    if (requesting != null || loading || _disposed) return;
    requesting = p;
    error = null;
    _notify();
    try {
      final current = await service.status(p);
      if (_disposed) return;
      if (current == PermissionAccess.unavailable ||
          current == PermissionAccess.restricted) {
        return;
      }
      if (current == PermissionAccess.permanent ||
          permissionAuthorized(current)) {
        await service.openSettings();
      } else {
        await service.request(p);
      }
    } catch (_) {
      if (!_disposed) error = 'request';
    } finally {
      if (!_disposed) {
        final requestError = error;
        final ongoing = _refreshing;
        if (ongoing != null) await ongoing;
        await refresh();
        if (requestError != null) error = requestError;
        requesting = null;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
