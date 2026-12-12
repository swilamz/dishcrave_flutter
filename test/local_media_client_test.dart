import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dishcrave_flutter/local_media_client.dart';

void main() {
  test('customer rating requests return validated totals for a restaurant and menu item', () async {
    final requests = <http.Request>[];
    final client = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => 'alice',
      token: () async => 'fixture-token',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          requests.length == 1
              ? '{"count":121,"average":4}'
              : '{"count":0,"average":null}',
          200,
        );
      }),
    );
    expect(await client.customerReviewSummary('cafe', expectedUid: 'alice'), (
      count: 121,
      average: 4.0,
    ));
    expect(
      await client.customerReviewSummary(
        'cafe',
        itemId: 'coffee',
        expectedUid: 'alice',
      ),
      (count: 0, average: null),
    );
    expect(requests.map((r) => r.url.path), [
      '/v1/business/restaurants/cafe/review-summary',
      '/v1/business/restaurants/cafe/items/coffee/review-summary',
    ]);
    for (final request in requests) {
      expect(request.method, 'GET');
      expect(request.body, isEmpty);
      expect(request.headers['Authorization'], 'Bearer fixture-token');
      expect(request.followRedirects, isFalse);
    }
  });

  test('customer ratings reject malformed totals and responses from a previous account', () async {
    var uid = 'alice';
    final started = Completer<void>();
    final delayed = Completer<http.Response>();
    var requests = 0;
    final client = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => uid,
      token: () async => 'fixture-token',
      client: MockClient((_) async {
        if (++requests == 1) {
          return http.Response('{"count":1,"average":6}', 200);
        }
        started.complete();
        return delayed.future;
      }),
    );
    await expectLater(
      client.customerReviewSummary('cafe', expectedUid: uid),
      throwsA(isA<MediaFailure>()),
    );
    final pending = expectLater(
      client.customerReviewSummary('cafe', expectedUid: uid),
      throwsA(isA<MediaFailure>()),
    );
    await started.future;
    uid = 'bob';
    delayed.complete(http.Response('{"count":1,"average":4}', 200));
    await pending;
  });

  test('duplicate image consumers share one cancellable request', () async {
    final httpClient = _HeldImageClient();
    final client = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => 'alice',
      token: () async => 'token',
      client: httpClient,
    );
    final first = client.requestImage('photo');
    final second = client.requestImage('photo');
    final wire = await httpClient.started.future;
    expect(httpClient.calls, 1);
    first.cancel();
    var aborted = false;
    unawaited(wire.abortTrigger!.then((_) => aborted = true));
    await Future<void>.delayed(Duration.zero);
    expect(aborted, isFalse);
    final result = expectLater(second.bytes, throwsA(isA<MediaFailure>()));
    second.cancel();
    await result;
    await Future<void>.delayed(Duration.zero);
    expect(aborted, isTrue);
  });

  test(
    'an earlier session cannot refill the image cache after sign out',
    () async {
      final old = Completer<http.Response>();
      final started = Completer<void>();
      var requests = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'alice',
        token: () async => 'token',
        // MockClient deliberately ignores abort so a late network completion
        // exercises the client-side session guard.
        client: MockClient((_) async {
          if (++requests == 1) {
            started.complete();
            return old.future;
          }
          return http.Response.bytes([2], 200);
        }),
      );
      final previous = expectLater(
        client.image('photo'),
        throwsA(isA<MediaFailure>()),
      );
      await started.future;
      client.clearSession();
      expect(await client.image('photo'), [2]);
      old.complete(http.Response.bytes([1], 200));
      await previous;
      expect(await client.image('photo'), [2]);
      expect(requests, 2);
    },
  );

  test(
    'image cache keeps recently used entries within its entry budget',
    () async {
      var requests = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'alice',
        token: () async => 'token',
        client: MockClient((_) async {
          requests++;
          return http.Response.bytes([1], 200);
        }),
      );
      for (int index = 0; index < 128; index++) {
        await client.image('photo-$index');
      }
      await client.image('photo-0');
      await client.image('photo-128');
      await client.image('photo-0');
      expect(requests, 129);
      await client.image('photo-1');
      expect(requests, 130);
    },
  );

  test('HTTPS team base URL resolves stable media IDs with bearer headers, never tokens in URLs', () async {
    final requests = <http.Request>[];
    final client = LocalMediaClient(
      baseUrl: 'https://mac.test-tail.ts.net',
      userId: () => 'alice',
      token: () async => 'private-token',
      client: MockClient((r) async {
        requests.add(r);
        return http.Response.bytes([1, 2, 3], 200);
      }),
    );
    await client.image('stable-media-id');
    await client.image('stable-media-id', thumbnail: true);
    final video = await client.videoSource('stable-video-id');
    expect(
      video.url.toString(),
      'https://mac.test-tail.ts.net/v1/media/stable-video-id',
    );
    expect(video.url.hasQuery, false);
    expect(video.headers['Authorization'], 'Bearer private-token');
    expect(requests.map((r) => r.url.path), [
      '/v1/media/stable-media-id',
      '/v1/media/stable-media-id/thumbnail',
    ]);
    expect(
      requests.every(
        (r) =>
            r.headers['Authorization'] == 'Bearer private-token' &&
            !r.followRedirects,
      ),
      true,
    );
  });
  test(
    'media reads refresh an expired identity token once and recover',
    () async {
      var refreshes = 0, calls = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://mac.test-tail.ts.net',
        userId: () => 'alice',
        token: () async => 'expired',
        refreshToken: () async {
          refreshes++;
          return 'fresh';
        },
        client: MockClient((r) async {
          calls++;
          return r.headers['Authorization'] == 'Bearer fresh'
              ? http.Response.bytes([7], 200)
              : http.Response('{}', 401);
        }),
      );
      expect(await client.image('stable-id'), [7]);
      expect(refreshes, 1);
      expect(calls, 2);
      expect(await client.image('stable-id'), [7]);
      expect(calls, 2);
    },
  );
  test('invalid environment URLs are rejected before network access', () {
    for (final url in [
      '',
      'file:///tmp/media',
      'https://user:secret@host.test',
      'https://host.test?token=secret',
      'https://host.test/#token',
      'https://host.test/nested',
    ]) {
      final client = LocalMediaClient(
        baseUrl: url,
        token: () async => 'token',
        userId: () => 'alice',
      );
      expect(() => client.uri('/v1/media/id'), throwsA(isA<MediaFailure>()));
    }
  });
  test('failed image requests can recover; account changes do not reuse image cache', () async {
    var uid = 'alice', online = false, calls = 0;
    final client = LocalMediaClient(
      baseUrl: 'https://mac.test-tail.ts.net',
      userId: () => uid,
      token: () async => 'token',
      client: MockClient((r) async {
        calls++;
        if (!online) throw const SocketException('offline');
        return http.Response.bytes([8], 200);
      }),
    );
    await expectLater(client.image('stable-id'), throwsA(isA<MediaFailure>()));
    online = true;
    expect(await client.image('stable-id'), [8]);
    uid = 'bob';
    expect(await client.image('stable-id'), [8]);
    expect(calls, 3);
  });
  test(
    'video credentials cannot be assigned to a different signed-in account',
    () async {
      var uid = 'alice';
      final client = LocalMediaClient(
        baseUrl: 'https://mac.test-tail.ts.net',
        userId: () => uid,
        token: () async {
          uid = 'bob';
          return 'token';
        },
      );
      await expectLater(
        client.videoSource('video-id'),
        throwsA(isA<MediaFailure>()),
      );
    },
  );
  test(
    'social writes reject an account mismatch before contacting the server',
    () async {
      var sent = false;
      final client = LocalMediaClient(
        baseUrl: 'http://127.0.0.1:8080',
        userId: () => 'bob',
        token: () async => 'token',
        client: MockClient((request) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        client.socialRequest('/v1/social/follow/user/target', {
          'selected': true,
        }, expectedUid: 'alice'),
        throwsA(isA<MediaFailure>()),
      );
      expect(sent, false);
    },
  );
  test(
    'social writes are cancelled if identity changes during token lookup',
    () async {
      var uid = 'alice', sent = false;
      final client = LocalMediaClient(
        baseUrl: 'http://127.0.0.1:8080',
        userId: () => uid,
        token: () async {
          uid = 'bob';
          return 'token';
        },
        client: MockClient((request) async {
          sent = true;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        client.socialRequest('/v1/social/notifications/read', {
          'ids': ['notice'],
        }, expectedUid: 'alice'),
        throwsA(isA<MediaFailure>()),
      );
      expect(sent, false);
    },
  );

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
  test(
    'an upload cannot start or retry after its business session is revoked',
    () async {
      final folder = await Directory.systemTemp.createTemp('media-session-');
      final file = await File('${folder.path}/photo.jpg')
          .writeAsBytes([1, 2, 3]);
      addTearDown(() => folder.delete(recursive: true));
      var allowed = true, sends = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'alice',
        token: () async => 'token',
        uploadClient: () => MockClient((_) async {
          sends++;
          allowed = false;
          return http.Response('{}', 503);
        }),
      );
      await expectLater(
        client.upload(
          file.path,
          'post-testing',
          0,
          expectedUid: 'alice',
          onProgress: (_) {},
          checkSession: () {
            if (!allowed) {
              throw const MediaFailure('Restaurant access changed.');
            }
          },
        ),
        throwsA(isA<MediaFailure>()),
      );
      expect(sends, 1);
      await expectLater(
        client.upload(
          file.path,
          'post-testing',
          0,
          expectedUid: 'alice',
          onProgress: (_) {},
          checkSession: () {
            if (!allowed) {
              throw const MediaFailure('Restaurant access changed.');
            }
          },
        ),
        throwsA(isA<MediaFailure>()),
      );
      expect(sends, 1);
    },
  );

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
    'a story upload or publish cannot switch to another Firebase account',
    () async {
      var uid = 'alice', sends = 0;
      final token = Completer<String?>();
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => uid,
        token: () => token.future,
        client: MockClient((_) async {
          sends++;
          return http.Response('{}', 200);
        }),
      );
      final publish = client.publish('post-testing', {
        'authorRestaurantId': 'cafe',
      }, expectedUid: 'alice');
      uid = 'bob';
      token.complete('test-token');
      await expectLater(publish, throwsA(isA<MediaFailure>()));
      await expectLater(
        client.upload(
          'never-read.jpg',
          'post-testing',
          0,
          expectedUid: 'alice',
          onProgress: (_) {},
        ),
        throwsA(isA<MediaFailure>()),
      );
      await expectLater(
        client.publish('post-testing', {}, expectedUid: 'alice'),
        throwsA(isA<MediaFailure>()),
      );
      expect(sends, isZero);
    },
  );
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
            contains('Tailscale'),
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

class _HeldImageClient extends http.BaseClient {
  final started = Completer<http.AbortableRequest>();
  int calls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls++;
    final cancellable = request as http.AbortableRequest;
    started.complete(cancellable);
    await cancellable.abortTrigger;
    throw http.RequestAbortedException(request.url);
  }
}
