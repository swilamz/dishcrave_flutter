import 'dart:convert';

import 'package:dishcrave_flutter/profile_draft.dart';
import 'package:dishcrave_flutter/profile_remote.dart';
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
              'draft': {
                'displayName': 'Nour',
                'handle': 'nour',
                'bio': 'Breakfast first.',
              },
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

  test(
    'reports token, validation, and verification failures without the token',
    () async {
      Future<void> expectFailure({
        required Future<String?> Function() token,
        required http.Response? response,
        required String message,
        Exception? transport,
      }) async {
        final directory = SqlProfileDirectory(
          baseUrl: 'http://api.test',
          token: token,
          client: MockClient((request) async {
            if (transport != null) throw transport;
            return response!;
          }),
        );
        final failure = directory.load('uid-1');
        await expectLater(failure, throwsA(isA<ProfileApiException>()));
        try {
          await failure;
        } on ProfileApiException catch (error) {
          expect(error.message, message);
          expect(error.toString(), isNot(contains('secret-token')));
          expect(error.toString(), isNot(contains('Bearer')));
        }
      }

      await expectFailure(
        token: () async => null,
        response: null,
        message: 'Sign in again before saving your profile.',
      );
      await expectFailure(
        token: () async => 'secret-token',
        response: http.Response('{"error":"Bearer secret-token expired"}', 401),
        message: 'Sign in again before saving your profile.',
      );
      await expectFailure(
        token: () async => 'secret-token',
        response: http.Response(
          '{"error":"Add your name and username before finishing."}',
          400,
        ),
        message: 'Add your name and username before finishing.',
      );
      await expectFailure(
        token: () async => 'secret-token',
        response: http.Response(
          '{"error":"Dishcrave cannot verify your account right now."}',
          503,
        ),
        message: 'Dishcrave cannot verify your account right now.',
      );
      await expectFailure(
        token: () async => 'secret-token',
        response: null,
        transport: http.ClientException('Connection refused'),
        message: 'Looks like we\'ve lost the connection. Your cravings aren\'t going anywhere! 🍔',
      );
    },
  );
}
