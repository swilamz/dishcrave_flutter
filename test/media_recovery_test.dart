import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/remote_media_image.dart';

void main() {
  testWidgets(
    'lookahead skips flings, warms exactly one image and reuses its decode',
    (tester) async {
      final paths = <String>[];
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'a',
        token: () async => 'test',
        client: MockClient((request) async {
          paths.add(request.url.path);
          return http.Response.bytes(
            File('assets/food/pasta.jpg').readAsBytesSync(),
            200,
          );
        }),
      );
      final loader = FeedPreloader();
      addTearDown(loader.cancel);
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final context = tester.element(find.byType(Scaffold));
      void warm(String id) =>
          loader.warm(context, client, id, thumbnail: true, size: 480);
      warm('old');
      await tester.pump(const Duration(milliseconds: 80));
      warm('next');
      await tester.pump(const Duration(milliseconds: 100));
      warm('next');
      expect(paths, isEmpty);
      await tester.pump(const Duration(milliseconds: 25));
      await tester.pumpAndSettle();
      expect(paths.single, contains('next'));
      final hit = client.requestImage('next', thumbnail: true);
      final bytes = hit.initialBytes!;
      expect(await hit.bytes, same(bytes));
      final key = await mediaProvider(
        bytes,
        480,
      ).obtainKey(ImageConfiguration.empty);
      expect(PaintingBinding.instance.imageCache.containsKey(key), isTrue);
      warm('cancelled');
      loader.cancel();
      await tester.pump(const Duration(milliseconds: 160));
      expect(paths, hasLength(1));
    },
  );

  testWidgets('returning to a cached feed image skips the loading frame', (
    tester,
  ) async {
    var requests = 0;
    var uid = 'alice';
    final client = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => uid,
      token: () async => 'test',
      client: MockClient((_) async {
        requests++;
        return http.Response.bytes(
          File('assets/food/pasta.jpg').readAsBytesSync(),
          200,
        );
      }),
    );
    Widget photo() =>
        MaterialApp(home: RemoteMediaImage('photo', client: client));
    await tester.pumpWidget(photo());
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(photo());
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(Image), findsOneWidget);
    expect(requests, 1);
    await tester.pumpWidget(const SizedBox());
    uid = 'bob';
    await tester.pumpWidget(photo());
    expect(find.byType(Image), findsNothing);
    await tester.pumpAndSettle();
    expect(requests, 2);
  });
  testWidgets(
    'failed avatars recover on resume without refetching successful images',
    (tester) async {
      final bytes = File('assets/food/pasta.jpg').readAsBytesSync();
      var online = false, requests = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://test.tailnet.ts.net',
        userId: () => 'alice',
        token: () async => 'token',
        client: MockClient((_) async {
          requests++;
          if (!online) throw const SocketException('offline');
          return http.Response.bytes(bytes, 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 44,
              height: 44,
              child: RemoteMediaImage(
                'avatar-id',
                client: client,
                fallback: const Text('fallback'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('fallback'), findsOneWidget);
      online = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(requests, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requests, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(tester.takeException(), isNull);
    },
  );
}
