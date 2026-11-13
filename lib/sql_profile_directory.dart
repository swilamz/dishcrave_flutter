import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'profile_draft.dart';
import 'profile_remote.dart';

/// Debug builds can reach a machine on the local network with
/// `--dart-define=API_BASE_URL=http://YOUR_MAC_IP:8080`.
/// Release builds require https.
String dishcraveApiBase() {
  const defined = String.fromEnvironment('API_BASE_URL');
  if (defined.isNotEmpty) return defined;
  return 'http://127.0.0.1:8080';
}

/// Profile storage behind the Node.js API. Identity comes from the Firebase
/// ID token, not from the user id passed by the client.
class SqlProfileDirectory implements ProfileDirectory {
  SqlProfileDirectory({
    required this.baseUrl,
    http.Client? client,
    Future<String?> Function()? token,
  }) : _client = client ?? http.Client(),
       _token = token ?? _firebaseToken;

  final String baseUrl;
  final http.Client _client;
  final Future<String?> Function() _token;

  static Future<String?> _firebaseToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken();
  }

  @override
  Future<ProfileRecord?> load(String userId) async {
    final body = await _send('GET', '/v1/me');
    final user = body['user'];
    if (user is! Map) return null;
    final record = _record(Map<String, dynamic>.from(user));
    if (record.draft.provider.isEmpty) record.draft.provider = 'phone';
    final firebaseUid = user['firebaseUid']?.toString() ?? '';
    if (firebaseUid.isNotEmpty && firebaseUid != userId) {
      throw StateError('The signed-in account does not match this profile.');
    }
    return record;
  }

  @override
  Future<void> save({
    required String userId,
    required ProfileDraft draft,
    required bool profileComplete,
    required String accountKind,
    required String displayName,
    required String handle,
  }) async {
    final kind = accountKind == 'business' || draft.kind == 'business'
        ? 'business'
        : 'reviewer';
    await _send('PUT', '/v1/me/profile', {
      'displayName': displayName,
      'username': handle,
      'bio': kind == 'business' ? draft.businessBio : draft.bio,
      'photoUrl': kind == 'business' ? draft.logo : draft.avatar,
      'cuisines': draft.cuisines,
      'diets': draft.diets,
      'priceBand': draft.priceBand,
      if (draft.phone.trim().isNotEmpty) 'phone': draft.phone.trim(),
      'draft': draft.toJson(),
    });
    await _send('PUT', '/v1/me/onboarding', {
      'kind': kind,
      'draft': draft.toJson(),
    });
    if (profileComplete) {
      await _send('POST', '/v1/me/onboarding/complete');
    }
  }

  @override
  Future<bool> isHandleAvailable(String handle) async {
    final value = handle.trim();
    if (!handlePattern.hasMatch(value) ||
        reservedHandles.contains(value.toLowerCase())) {
      return false;
    }
    final body = await _send(
      'GET',
      '/v1/handles/${Uri.encodeComponent(value)}',
    );
    return body['available'] == true;
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, dynamic>? jsonBody,
  ]) async {
    if (kReleaseMode && baseUrl.startsWith('http://')) {
      throw ProfileApiException(
        method: method,
        path: path,
        message: 'Release builds need an https API address.',
      );
    }
    final String token;
    try {
      final value = await _token();
      if (value == null || value.isEmpty) {
        throw ProfileApiException(
          method: method,
          path: path,
          message: 'Sign in again before saving your profile.',
        );
      }
      token = value;
    } on ProfileApiException {
      rethrow;
    } catch (error) {
      _logFailure(method, path, null, error.runtimeType.toString());
      throw ProfileApiException(
        method: method,
        path: path,
        message: 'Sign in again before saving your profile.',
      );
    }
    final http.StreamedResponse response;
    try {
      response = await _client.send(
        http.Request(method, Uri.parse('$baseUrl$path'))
          ..headers.addAll({
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          })
          ..body = jsonEncode(jsonBody ?? const {}),
      );
    } catch (error) {
      _logFailure(method, path, null, error.runtimeType.toString());
      throw ProfileApiException(
        method: method,
        path: path,
        message: 'Looks like we\'ve lost the connection. Your cravings aren\'t going anywhere! 🍔',
      );
    }
    final text = await response.stream.bytesToString();
    Map<String, dynamic> body = {};
    if (text.isNotEmpty) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) body = Map<String, dynamic>.from(decoded);
      } catch (error) {
        _logFailure(
          method,
          path,
          response.statusCode,
          error.runtimeType.toString(),
        );
      }
    }
    if (response.statusCode == 404 && method == 'GET' && path == '/v1/me') {
      return {};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _messageFor(
        response.statusCode,
        body['error']?.toString(),
      );
      _logFailure(method, path, response.statusCode, message);
      throw ProfileApiException(
        method: method,
        path: path,
        statusCode: response.statusCode,
        message: message,
      );
    }
    return body;
  }

  String _messageFor(int status, String? server) {
    final safe = _safeServerMessage(server);
    return switch (status) {
      400 => safe ?? 'Check your name and username, then try again.',
      401 => 'Sign in again before saving your profile.',
      403 => safe ?? 'This account cannot finish that step.',
      409 => safe ?? 'That username is already taken.',
      503 => safe ?? 'Dishcrave cannot verify your account right now.',
      _ => safe ?? 'Your profile could not be saved online.',
    };
  }

  String? _safeServerMessage(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty || value.length > 180) return null;
    if (RegExp(
      r'bearer|eyJ|token|password|secret|firebase',
      caseSensitive: false,
    ).hasMatch(value)) {
      return null;
    }
    return value;
  }

  void _logFailure(String method, String path, int? status, String detail) {
    if (!kDebugMode) return;
    final clean = detail
        .replaceAll(
          RegExp(r'Bearer\s+\S+', caseSensitive: false),
          'Bearer [redacted]',
        )
        .replaceAll(RegExp(r'eyJ[A-Za-z0-9_\-]{10,}'), '[redacted]');
    final code = status == null ? '' : ' ($status)';
    debugPrint('Dishcrave API $method $path failed$code: $clean');
  }

  ProfileRecord _record(Map<String, dynamic> user) {
    final rawDraft = user['draft'];
    final draft = rawDraft is Map
        ? ProfileDraft.fromJson(Map<String, dynamic>.from(rawDraft))
        : ProfileDraft();
    if (draft.displayName.isEmpty) {
      draft.displayName = user['displayName']?.toString() ?? '';
    }
    if (draft.handle.isEmpty) draft.handle = user['username']?.toString() ?? '';
    if (draft.bio.isEmpty) draft.bio = user['bio']?.toString() ?? '';
    if (draft.avatar.isEmpty) draft.avatar = user['photoUrl']?.toString() ?? '';
    draft.kind = user['role']?.toString() == 'business'
        ? 'business'
        : draft.kind;
    return ProfileRecord(
      draft: draft,
      profileComplete: user['profileComplete'] == true,
      accountKind: user['role']?.toString() ?? '',
      displayName: user['displayName']?.toString() ?? draft.displayName,
      handle: user['username']?.toString() ?? draft.handle,
    );
  }
}
