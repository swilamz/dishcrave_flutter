import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:dishcrave_flutter/media_disk_cache.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/account_device_writes.dart';

void main() {
  late Directory dir;
  late MediaDiskCache disk;
  int calls = 0, status = 200;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    disk = MediaDiskCache(directory: () async => dir, limit: 6);
    calls = 0;
    status = 200;
  });
  tearDown(() async {
    await disk.idle;
    await dir.delete(recursive: true);
  });
  LocalMediaClient client(String uid) => LocalMediaClient(
    baseUrl: 'https://example.org',
    diskCache: disk,
    userId: () => uid,
    token: () async => 'token',
    client: MockClient(
      (_) async => http.Response.bytes([++calls, 2, 3], status),
    ),
  );
  test(
    'survives restart, isolates accounts, caps bytes and clears sign-out',
    () async {
      expect((await client('a').image('1')).first, 1);
      expect((await client('a').image('1')).first, 1);
      expect((await client('b').image('1')).first, 2);
      await client('a').image('2');
      await client('a').image('3');
      final a = client('a');
      expect((await a.image('1')).first, 5);
      a.clearSession();
      expect((await client('a').image('1')).first, 6);
      expect((await client('b').image('1')).first, 2);
    },
  );
  for (final code in [403, 404]) {
    test('stale media is rechecked and $code removes both variants', () async {
      final a = client('a');
      await a.image('img', thumbnail: true);
      await disk.put(
        'a',
        'img',
        false,
        Uint8List(3),
        DateTime.now().subtract(const Duration(hours: 1)),
      );
      status = code;
      await expectLater(a.image('img'), throwsA(isA<MediaFailure>()));
      expect(calls, 2);
      await expectLater(
        a.image('img', thumbnail: true),
        throwsA(isA<MediaFailure>()),
      );
      expect(calls, 3);
    });
  }
  test(
    'block updates revoke both tiers and closure prevents delayed writes',
    () async {
      final a = client('closing-user');
      await a.image('x');
      a.visibilityChanged('closing-user', 10);
      expect((await a.image('x')).first, 2);
      await stopAccountWrites('closing-user');
      await disk.clear('closing-user');
      await disk.put('closing-user', 'x', false, Uint8List(2), DateTime.now());
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );
}
