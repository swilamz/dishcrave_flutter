import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
  String _key(String value) => base64Url.encode(utf8.encode(value));
  File _file(Directory dir, String id, bool thumb) =>
      File('${dir.path}/${_key(id)}.${thumb ? 1 : 0}');

  Future<void> _run(String uid, Future<void> Function(Directory) action) {
    return _tail = _tail.then((_) async {
      try {
        final parent = await directory();
        await action(
          Directory('${parent.path}/dishcrave-images-v1/${_key(uid)}'),
        );
      } on Exception {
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
    final files = <(File, FileStat)>[];
    var size = bytes.length;
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File) continue;
      if (file.path == dest.path || file.path.endsWith('.tmp')) {
        await file.delete();
        continue;
      }
      final stat = await file.stat();
      files.add((file, stat));
      size += stat.size;
    }
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (file, stat) in files) {
      if (size <= limit) break;
      await file.delete();
      size -= stat.size;
    }
    final temp = File('${dest.path}.tmp');
    await temp.writeAsBytes(bytes);
    await temp.setLastModified(checked);
    await temp.rename(dest.path);
  });

  Future<void> remove(String uid, String id, bool thumb) =>
      _run(uid, (dir) async {
        final file = _file(dir, id, thumb);
        if (await file.exists()) await file.delete();
      });

  Future<void> clear(String uid) => _run(uid, (dir) async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });
}
