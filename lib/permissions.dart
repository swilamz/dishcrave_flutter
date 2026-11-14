import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppPermission { notifications, photos, camera }

enum PermissionAccess { unknown, granted, denied, permanent, picker }

/// Talks to iOS and Android for notification and camera access.
/// Photos stay on the system picker, so this never asks for the whole library.
abstract class DishcravePermissions {
  static DishcravePermissions instance = ChannelDishcravePermissions();

  Future<PermissionAccess> status(AppPermission permission);
  Future<PermissionAccess> request(AppPermission permission);
  Future<void> openSettings();
}

class ChannelDishcravePermissions implements DishcravePermissions {
  static const _channel = MethodChannel('dishcrave/permissions');

  @override
  Future<PermissionAccess> status(AppPermission permission) async {
    if (permission == AppPermission.photos) {
      return _parse(
        await _invoke('status', permission),
        fallback: PermissionAccess.picker,
      );
    }
    return _parse(await _invoke('status', permission));
  }

  @override
  Future<PermissionAccess> request(AppPermission permission) async {
    if (permission == AppPermission.photos) return PermissionAccess.picker;
    final current = await status(permission);
    if (current == PermissionAccess.granted ||
        current == PermissionAccess.permanent) {
      return current;
    }
    final prefs = await SharedPreferences.getInstance();
    final declinedKey = 'permissions.declined.${permission.name}';
    if (prefs.getBool(declinedKey) == true) return PermissionAccess.permanent;
    final next = _parse(await _invoke('request', permission));
    if (next != PermissionAccess.granted) {
      await prefs.setBool(declinedKey, true);
    }
    return next == PermissionAccess.unknown ? PermissionAccess.denied : next;
  }

  @override
  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  Future<String?> _invoke(String method, AppPermission permission) async {
    try {
      return await _channel.invokeMethod<String>(method, {
        'kind': permission.name,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  PermissionAccess _parse(
    String? value, {
    PermissionAccess fallback = PermissionAccess.unknown,
  }) {
    return switch (value) {
      'granted' => PermissionAccess.granted,
      'denied' => PermissionAccess.denied,
      'permanent' => PermissionAccess.permanent,
      'picker' => PermissionAccess.picker,
      _ => fallback,
    };
  }
}
