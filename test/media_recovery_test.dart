import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/remote_media_image.dart';

void main() {
  testWidgets(
    'failed avatars recover on resume without refetching successful images',
    (tester) async {
      final bytes = await File('assets/food/pasta.jpg').readAsBytes();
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
