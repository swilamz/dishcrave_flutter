import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dishcrave_flutter/local_media_client.dart';

void main() {
  test('upload streams bytes, sends auth, reports progress, and retries a server failure', () async {
    final folder = await Directory.systemTemp.createTemp('media-client-');
    final file = await File('${folder.path}/photo.jpg')
        .writeAsBytes(List.filled(100, 1));
    addTearDown(() => folder.delete(recursive: true));
    var attempts = 0;
    final progress = <double>[];
    final client = LocalMediaClient(
      baseUrl: 'http://192.168.1.10:8080',
      userId: () => 'alice',
      token: () async => 'token',
      uploadClient: () => MockClient((r) async {
        expect(r.headers['Authorization'], 'Bearer token');
        expect(r.bodyBytes.length, 100);
        expect(r.url.queryParameters, {'postId': 'post-testing', 'slot': '0'});
        attempts++;
        return http.Response(
          attempts == 1 ? '{}' : '{"mediaId":"one"}',
          attempts == 1 ? 503 : 201,
        );
      }),
    );
    final result = await client.upload(
      file.path,
      'post-testing',
      0,
      onProgress: progress.add,
    );
    expect(result['mediaId'], 'one');
    expect(attempts, 2);
    expect(progress.last, 1);
  });
  test('publish uses stable IDs; account changes reject the result', () async {
    String? uid = 'alice';
    final client = LocalMediaClient(
      baseUrl: 'http://192.168.1.10:8080',
      userId: () => uid,
      token: () async => 'token',
      client: MockClient((r) async {
        expect(jsonDecode(r.body)['mediaIds'], ['stable-id']);
        uid = 'bob';
        return http.Response('{"published":true}', 200);
      }),
    );
    await expectLater(
      client.publish('post-testing', {
        'mediaIds': ['stable-id'],
      }),
      throwsA(isA<MediaFailure>()),
    );
  });
  test(
    'unavailable server gives an actionable error and never reports success',
    () async {
      final client = LocalMediaClient(
        baseUrl: 'http://192.168.1.10:8080',
        userId: () => 'alice',
        token: () async => 'token',
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      await expectLater(
        client.health(),
        throwsA(
          isA<MediaFailure>().having(
            (e) => e.message,
            'message',
            contains('same Wi-Fi'),
          ),
        ),
      );
      await expectLater(client.image('missing'), throwsA(isA<MediaFailure>()));
      await expectLater(
        client.publish('post-testing', {}),
        throwsA(isA<MediaFailure>()),
      );
    },
  );
}
