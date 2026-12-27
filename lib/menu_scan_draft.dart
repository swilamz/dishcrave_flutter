import 'account_device_writes.dart' show writeAccountData;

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
  static final _imageName = RegExp(r'^[a-f0-9]{32}\.image$');
  static const _referencePrefix = 'menu-draft:';

  Future<Map<String, dynamic>?> load(String uid, String restaurant) async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(key(uid, restaurant));
    if (value == null) return null;
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      if (!_paths(data).any(_mayBeOwned)) return data;
      final root = await _root();
      final resolved = _mapPaths(data, (path) => _resolve(path, root));
      final portable = _mapPaths(resolved, (path) => _portable(path, root));
      final encoded = jsonEncode(portable);
      if (encoded != value) {
        await writeAccountData(uid, () async {
          await preferences.setString(key(uid, restaurant), encoded);
        });
      }
      return resolved;
    } catch (_) {
      return null;
    }
  }

  String _resolve(String path, Directory root) {
    final name = _ownedName(path, root);
    if (name == null) return path;
    final current = '${root.path}/$name';
    // Portable references always resolve within this installation. Upgrade
    // old absolute references only when their copied file actually exists.
    return path.startsWith(_referencePrefix) || File(current).existsSync()
        ? current
        : path;
  }

  bool _mayBeOwned(String path) =>
      path.startsWith(_referencePrefix) ||
      _imageName.hasMatch(path.split('/').last);

  String? _ownedName(String path, Directory root) {
    if (path.startsWith(_referencePrefix)) {
      final name = path.substring(_referencePrefix.length);
      return _imageName.hasMatch(name) ? name : null;
    }
    if (!path.startsWith('/') ||
        path.contains('\\') ||
        path.split('/').any((part) => part == '..' || part == '.')) {
      return null;
    }
    final segments = path.split('/');
    final name = segments.last;
    if (!_imageName.hasMatch(name)) return null;
    final parent = segments.take(segments.length - 1).join('/');
    // Legacy iOS absolute paths can contain a previous container UUID. Only
    // copied files from our named draft folder may migrate by their generated
    // filename; arbitrary originals elsewhere retain their exact source path.
    if (parent == root.path ||
        parent.split('/').last == 'menu-scan-drafts' &&
            root.path.split('/').last == 'menu-scan-drafts') {
      return name;
    }
    return null;
  }

  String _portable(String path, Directory root) {
    final name = _ownedName(path, root);
    return name != null && path == '${root.path}/$name'
        ? '$_referencePrefix$name'
        : path;
  }

  Map<String, dynamic> _mapPaths(
    Map<String, dynamic> value,
    String Function(String) convert,
  ) {
    final result = Map<String, dynamic>.from(value);
    final pages = value['pages'];
    if (pages is List) {
      result['pages'] = pages.map((v) => v is String ? convert(v) : v).toList();
    }
    final sources = value['sources'];
    if (sources is Map) {
      result['sources'] = sources.map(
        (k, v) => MapEntry(k, v is String ? convert(v) : v),
      );
    }
    return result;
  }

  Future<void> save(
    String uid,
    String restaurant,
    Map<String, dynamic> data,
  ) async {
    await writeAccountData(uid, () async {
      final old = await load(uid, restaurant);
      final ownedRoot = _paths(data).any(_mayBeOwned) ? await _root() : null;
      final resolved = ownedRoot == null
          ? data
          : _mapPaths(data, (path) => _resolve(path, ownedRoot));
      final portable = ownedRoot == null
          ? resolved
          : _mapPaths(resolved, (path) => _portable(path, ownedRoot));
      await (await SharedPreferences.getInstance()).setString(
        key(uid, restaurant),
        jsonEncode(portable),
      );
      await _remove(_paths(old).difference(_paths(resolved)));
    });
  }

  Set<String> _paths(Map<String, dynamic>? value) => {
    if (value?['pages'] is List)
      ...(value!['pages'] as List).whereType<String>(),
    if (value?['sources'] is Map)
      ...(value!['sources'] as Map).values.whereType<String>(),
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
          _imageName.hasMatch(path.substring(root.path.length + 1))) {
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
