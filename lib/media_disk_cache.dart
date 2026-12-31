import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import 'account_device_writes.dart';

/// Serialize cache changes so an old download cannot finish writing after
/// sign-out. Modification time means last server check, never last access.
class MediaDiskCache {
  MediaDiskCache({
    this.directory = getApplicationCacheDirectory,
    this.limit = 64 * 1024 * 1024,
  });
  final Future<Directory> Function() directory;
  final int limit;
  Future<void> _tail = Future.value();
  Future<void> get idle => _tail;
  // Base64 names can alias on case-insensitive filesystems. A single
  // lowercase representation also bounds the component length for long IDs.
  String _key(String value) => sha256.convert(utf8.encode(value)).toString();
  String? _parent;
  String? _indexed;
  final _sizes = <String, int>{};
  int _total = 0;
  @visibleForTesting
  int scans = 0;

  void _forget(String path) {
    _total -= _sizes.remove(path) ?? 0;
  }

  // Only one production cache writer exists. Rebuild the eviction order
  // once per account, then maintain it on the serialized I/O queue.
  Future<void> _index(Directory dir) async {
    if (_indexed == dir.path) return;
    scans++;
    _indexed = null;
    _sizes.clear();
    _total = 0;
    final files = <(String, FileStat)>[];
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File) continue;
      if (file.path.endsWith('.tmp')) {
        await file.delete();
        continue;
      }
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file) files.add((file.path, stat));
    }
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (path, stat) in files) {
      _sizes[path] = stat.size;
      _total += stat.size;
    }
    _indexed = dir.path;
  }

  File _file(Directory dir, String id, bool thumb) =>
      File('${dir.path}/${_key(id)}.${thumb ? 1 : 0}');

  Future<void> _run(String uid, Future<void> Function(Directory) action) {
    return _tail = _tail.then((_) async {
      try {
        if (_parent == null) {
          final parent = await directory();
          final legacy = Directory('${parent.path}/dishcrave-images-v1');
          if (await legacy.exists()) await legacy.delete(recursive: true);
          _parent = parent.path;
        }
        await action(Directory('$_parent/dishcrave-images-v2/${_key(uid)}'));
      } on Exception {
        _indexed = null;
        // Temporary storage can be absent or reclaimed by the OS.
      }
    });
  }

  Future<(DateTime, Uint8List)?> read(
    String uid,
    String id,
    bool thumb,
    Duration ttl,
  ) async {
    (DateTime, Uint8List)? hit;
    await _run(uid, (dir) async {
      if (closingAccountsOnDevice.contains(uid)) return;
      final f = _file(dir, id, thumb);
      final stat = await f.stat();
      if (stat.type != FileSystemEntityType.file) return;
      final age = DateTime.now().difference(stat.modified);
      if (age.isNegative || age >= ttl || stat.size <= 0 || stat.size > limit) {
        await f.delete();
        _forget(f.path);
        return;
      }
      hit = (stat.modified, await f.readAsBytes());
    });
    return hit;
  }

  Future<void> put(
    String uid,
    String id,
    bool thumb,
    Uint8List bytes,
    DateTime checked,
  ) => _run(uid, (dir) async {
    if (closingAccountsOnDevice.contains(uid) ||
        bytes.isEmpty ||
        bytes.length > limit) {
      return;
    }
    await dir.create(recursive: true);
    final dest = _file(dir, id, thumb);
    await _index(dir);
    if (_sizes.containsKey(dest.path)) {
      if (await dest.exists()) await dest.delete();
      _forget(dest.path);
    }
    while (_sizes.isNotEmpty && _total + bytes.length > limit) {
      final oldest = File(_sizes.keys.first);
      if (await oldest.exists()) await oldest.delete();
      _forget(oldest.path);
    }
    final temp = File('${dest.path}.tmp');
    await temp.writeAsBytes(bytes);
    await temp.setLastModified(checked);
    await temp.rename(dest.path);
    _sizes[dest.path] = bytes.length;
    _total += bytes.length;
  });

  Future<void> remove(String uid, String id, bool thumb) =>
      _run(uid, (dir) async {
        final file = _file(dir, id, thumb);
        if (await file.exists()) await file.delete();
        _forget(file.path);
      });

  Future<void> clear(String uid) => _run(uid, (dir) async {
    if (_indexed == dir.path) {
      _indexed = null;
      _sizes.clear();
      _total = 0;
    }
    if (await dir.exists()) await dir.delete(recursive: true);
  });
}
