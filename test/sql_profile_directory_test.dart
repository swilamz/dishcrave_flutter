import 'dart:convert';

import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/sql_profile_directory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('loads an existing profile and refuses a mismatched account', () async {
    final directory = SqlProfileDirectory(
      baseUrl: 'http://api.test',
      token: () async => 'token',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer token');
        return http.Response(
          jsonEncode({
            'user': {
              'firebaseUid': 'uid-1',
              'username': 'nour',
              'displayName': 'Nour',
              'role': 'reviewer',
              'profileComplete': true,
              'bio': 'Breakfast first.',
              'photoUrl': '',
              'draft': {'displayName': 'Nour', 'handle': 'nour', 'bio': 'Breakfast first.'},
            },
          }),
          200,
        );
      }),
    );

    final record = await directory.load('uid-1');
    expect(record?.profileComplete, isTrue);
    expect(record?.handle, 'nour');
    expect(directory.load('someone-else'), throwsStateError);
  });

  test('saves the role through the API and keeps one account', () async {
    final calls = <String>[];
    final directory = SqlProfileDirectory(
      baseUrl: 'http://api.test',
      token: () async => 'token',
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path == '/v1/me/onboarding') {
          expect(body['kind'], 'business');
        }
        return http.Response(
          jsonEncode({
            'user': {
              'firebaseUid': 'uid-1',
              'role': body['kind'] ?? 'business',
              'profileComplete': request.url.path.endsWith('complete'),
            },
          }),
          200,
        );
      }),
    );
    final draft = ProfileDraft()
      ..displayName = 'Nour'
      ..handle = 'nour'
      ..kind = 'business'
      ..businessName = 'Morning Table';

    await directory.save(
      userId: 'uid-1',
      draft: draft,
      profileComplete: true,
      accountKind: 'business',
      displayName: 'Morning Table',
      handle: 'morning',
    );

    expect(calls, [
      'PUT /v1/me/profile',
      'PUT /v1/me/onboarding',
      'POST /v1/me/onboarding/complete',
    ]);
  });
}
