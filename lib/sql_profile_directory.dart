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
    await _send(
      'PUT',
      '/v1/me/profile',
      {
        'displayName': displayName,
        'username': handle,
        'bio': kind == 'business' ? draft.businessBio : draft.bio,
        'photoUrl': kind == 'business' ? draft.logo : draft.avatar,
        'cuisines': draft.cuisines,
        'diets': draft.diets,
        'priceBand': draft.priceBand,
        if (draft.phone.trim().isNotEmpty) 'phone': draft.phone.trim(),
        'draft': draft.toJson(),
      },
    );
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
    if (!handlePattern.hasMatch(value) || reservedHandles.contains(value.toLowerCase())) {
      return false;
    }
    final body = await _send('GET', '/v1/handles/${Uri.encodeComponent(value)}');
    return body['available'] == true;
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, dynamic>? jsonBody,
  ]) async {
    if (kReleaseMode && baseUrl.startsWith('http://')) {
      throw StateError('Release builds need an https API address.');
    }
    final token = await _token();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again before saving your profile.');
    }
    final response = await _client.send(
      http.Request(method, Uri.parse('$baseUrl$path'))
        ..headers.addAll({
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        })
        ..body = jsonEncode(jsonBody ?? const {}),
    );
    final text = await response.stream.bytesToString();
    Map<String, dynamic> body = {};
    if (text.isNotEmpty) {
      final decoded = jsonDecode(text);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    }
    if (response.statusCode == 404 && method == 'GET' && path == '/v1/me') {
      return {};
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        body['error']?.toString() ?? 'Your profile could not be saved online.',
      );
    }
    return body;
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
    draft.kind = user['role']?.toString() == 'business' ? 'business' : draft.kind;
    return ProfileRecord(
      draft: draft,
      profileComplete: user['profileComplete'] == true,
      accountKind: user['role']?.toString() ?? '',
      displayName: user['displayName']?.toString() ?? draft.displayName,
      handle: user['username']?.toString() ?? draft.handle,
    );
  }
}
