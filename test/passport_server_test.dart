import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/food_passport.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Db extends Fake implements FirebaseFirestore {}

void main() {
  test(
    'passport uses authenticated pages, linked venues and private visits only',
    () async {
      var count = 0;
      final client = LocalMediaClient(
        baseUrl: 'https://example.test',
        token: () async => 'token',
        userId: () => 'me',
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer token');
          final body = jsonDecode(request.body);
          expect(body.containsKey('uid'), false);
          http.Response ok(Object result) =>
              http.Response(jsonEncode(result), 200);
          switch (request.url.path) {
            case '/v1/community/read':
              return ok({'docs': []});
            case '/v1/passport/history':
              count++;
              if (body['group'] == 'reviews' && body['after'] == null) {
                return ok({'rows': [], 'after': 'next'});
              }
              return ok({
                'rows': [
                  if (body['group'] == 'reviews')
                    {'rid': 'a', 'rating': 4, 'createdAt': '2026-12-01'},
                  if (body['group'] == 'visits')
                    {
                      'id': 'a',
                      'date': '2026-12-02',
                      'dish': 'Tea',
                      'area': '',
                      'cuisine': '',
                      'cents': 1200,
                    },
                ],
              });
            case '/v1/passport/venues':
              expect(body['ids'], ['a']);
              return ok({
                'venues': [
                  {'id': 'a', 'name': 'Cafe', 'verificationStatus': 'approved'},
                ],
              });
            case '/v1/passport/visits':
              expect(request.method, 'PUT');
              expect(body['date'], '2026-12-02');
              expect(body.containsKey('venue'), false);
              return ok({'saved': true});
          }
          fail(request.url.path);
        }),
      );
      final source = CloudPassportSource(
        FirestorePosts(firestore: _Db(), media: client),
      );
      final history = await source.load('me');
      expect(count, 4);
      final book = history.journal('me', []);
      expect(book.entries, hasLength(2));
      expect(book.spent, 1200);
      await source.stamp('me', book.entries.first);
      await expectLater(source.load('other'), throwsA(isA<MediaFailure>()));
    },
  );
}
