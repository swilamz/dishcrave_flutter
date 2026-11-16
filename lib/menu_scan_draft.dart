import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'business_menu.dart';

/// Per-account local recovery only. Firestore remains the published menu source.
class MenuScanDraftStore {
  MenuScanDraftStore({this.directory});
  final Future<Directory> Function()? directory;
  String key(String uid, String restaurant) =>
      'menu_scan_v2_${base64Url.encode(utf8.encode('$uid/$restaurant'))}';
  Future<Map<String, dynamic>?> load(String uid, String restaurant) async {
    final value = (await SharedPreferences.getInstance()).getString(
      key(uid, restaurant),
    );
    if (value == null) return null;
    try {
      return jsonDecode(value) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(
    String uid,
    String restaurant,
    Map<String, dynamic> data,
  ) async {
    final old = await load(uid, restaurant);
    await (await SharedPreferences.getInstance()).setString(
      key(uid, restaurant),
      jsonEncode(data),
    );
    await _remove(_paths(old).difference(_paths(data)));
  }

  Set<String> _paths(Map<String, dynamic>? value) => {
    ...(value?['pages'] as List? ?? []).whereType<String>(),
    ...(value?['sources'] as Map? ?? {}).values.whereType<String>(),
  };

  Future<void> clear(String uid, String restaurant) async {
    final old = await load(uid, restaurant);
    await (await SharedPreferences.getInstance()).remove(key(uid, restaurant));
    await _remove(_paths(old));
  }

  Future<void> _remove(Set<String> paths) async {
    if (paths.isEmpty) return;
    final root = await _root();
    for (final path in paths) {
      // Only our own copied images can be deleted, never arbitrary source files.
      if (path.startsWith('${root.path}/') &&
          !path.substring(root.path.length + 1).contains('/')) {
        try {
          await File(path).delete();
        } catch (_) {
          /* Already removed. */
        }
      }
    }
  }

  Future<Directory> _root() async {
    if (directory != null) return directory!();
    final root = Directory(
      '${(await getApplicationSupportDirectory()).path}/menu-scan-drafts',
    );
    return root.create(recursive: true);
  }

  Future<String> keepPage(String path) async {
    final root = await _root();
    final target = '${root.path}/${newMenuId()}.image';
    await File(path).copy(target);
    return target;
  }
}
