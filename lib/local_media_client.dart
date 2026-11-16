import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class MediaFailure implements Exception {
  const MediaFailure(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// Stable IDs are persisted; the development LAN address is never saved in posts.
class LocalMediaClient {
  LocalMediaClient({
    String? baseUrl,
    Future<String?> Function()? token,
    Future<String?> Function()? refreshToken,
    String? Function()? userId,
    http.Client? client,
    http.Client Function()? uploadClient,
  }) : baseUrl =
           baseUrl ?? const String.fromEnvironment('MEDIA_SERVER_BASE_URL'),
       _token =
           token ??
           (() async => FirebaseAuth.instance.currentUser?.getIdToken()),
       _refreshToken =
           refreshToken ??
           token ??
           (() async => FirebaseAuth.instance.currentUser?.getIdToken(true)),
       _userId = userId ?? (() => FirebaseAuth.instance.currentUser?.uid),
       _client = client ?? http.Client(),
       _uploadClient = uploadClient ?? http.Client.new;
  static final shared = LocalMediaClient();
  final String baseUrl;
  final Future<String?> Function() _token;
  final Future<String?> Function() _refreshToken;
  final String? Function() _userId;
  final http.Client _client;
  final http.Client Function() _uploadClient;
  String? get userId => _userId();
  Uri uri(String path) {
    final base = Uri.tryParse(baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        (base.path.isNotEmpty && base.path != '/') ||
        !['http', 'https'].contains(base.scheme) ||
        (kReleaseMode && base.scheme != 'https')) {
      throw const MediaFailure(
        'Set the MacBook media server address for this build.',
      );
    }
    return base.resolve(path);
  }

  Future<Map<String, String>> headers({bool refresh = false}) async {
    final id = userId, token = await (refresh ? _refreshToken() : _token());
    if (id == null || token == null || id != userId) {
      throw const MediaFailure('Please sign in again before continuing.');
    }
    return {'Authorization': 'Bearer $token'};
  }

  Future<({Uri url, Map<String, String> headers})> videoSource(
    String id,
  ) async {
    final owner = userId;
    final auth = await headers();
    _checkUser(owner);
    return (url: uri('/v1/media/$id'), headers: auth);
  }

  void _checkUser(String? id) {
    if (id == null || id != userId) {
      throw const MediaFailure(
        'Account changed. Reopen your draft in the original account.',
      );
    }
  }

  Future<Map<String, dynamic>> socialRequest(
    String path,
    Map<String, dynamic> body, {
    String method = 'POST',
    String? expectedUid,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final owner = expectedUid ?? userId;
    _checkUser(owner);
    final request = http.Request(method, uri(path));
    final authHeaders = await headers();
    _checkUser(owner);
    request.headers.addAll({
      ...authHeaders,
      'Content-Type': 'application/json',
    });
    request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(timeout),
    ).timeout(timeout);
    _checkUser(owner);
    return _decode(response);
  }

  Future<void> health() async {
    try {
      final response = await _client
          .get(uri('/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        throw const MediaFailure('Start the media server on your MacBook.');
      }
    } on MediaFailure {
      rethrow;
    } catch (_) {
      throw const MediaFailure(
        'Cannot reach the media server. Check your connection and connect to Tailscale for team access, or the MacBook’s Wi-Fi for local access.',
      );
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const MediaFailure(
        'The media server returned an unexpected response.',
      );
    }
    if (response.statusCode >= 400) {
      throw MediaFailure(
        data['error'] as String? ?? 'Media request failed. Retry shortly.',
        code: data['errorCode'] as String?,
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> upload(
    String path,
    String postId,
    int slot, {
    required void Function(double) onProgress,
  }) async {
    final owner = userId;
    final file = File(path), length = await File(path).length();
    if (length > 100 * 1024 * 1024) {
      throw const MediaFailure('Each video must be 100 MB or smaller.');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      _checkUser(owner);
      final request = http.StreamedRequest(
        'POST',
        uri('/v1/media/upload')
            .replace(queryParameters: {'postId': postId, 'slot': '$slot'}),
      );
      request.headers.addAll(await headers());
      request.headers['Content-Type'] = 'application/octet-stream';
      request.contentLength = length;
      final connection = _uploadClient();
      try {
        var sent = 0;
        final responseFuture = connection
            .send(request)
            .then(http.Response.fromStream);
        final writeFuture = request.sink
            .addStream(
              file.openRead().map((chunk) {
                _checkUser(owner);
                sent += chunk.length;
                onProgress(sent / length);
                return chunk;
              }),
            )
            .whenComplete(() => request.sink.close());
        final response = await Future.wait([responseFuture, writeFuture])
            .timeout(const Duration(seconds: 130));
        _checkUser(owner);
        final result = response.first as http.Response;
        if (result.statusCode >= 500 && attempt == 0) continue;
        return _decode(result);
      } on MediaFailure {
        rethrow;
      } catch (_) {
        if (attempt == 1) {
          throw const MediaFailure(
            'Upload interrupted. Your draft is preserved. Reconnect to the MacBook and retry.',
          );
        }
      } finally {
        connection.close();
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    throw const MediaFailure('Upload failed. Please retry.');
  }

  Future<Map<String, dynamic>> publicProfile(String uid) async {
    final response = await _client
        .get(
          uri('/v1/profiles/${Uri.encodeComponent(uid)}'),
          headers: await headers(),
        )
        .timeout(const Duration(seconds: 15));
    return _decode(response);
  }

  Future<void> editPost(String id, Map<String, dynamic> metadata) async {
    final owner = userId;
    final response = await _client
        .patch(
          uri('/v1/posts/$id'),
          headers: {...await headers(), 'Content-Type': 'application/json'},
          body: jsonEncode(metadata),
        )
        .timeout(const Duration(seconds: 30));
    _checkUser(owner);
    _decode(response);
  }

  Future<void> deletePost(String id) async {
    final owner = userId;
    final response = await _client
        .delete(uri('/v1/posts/$id'), headers: await headers())
        .timeout(const Duration(seconds: 30));
    _checkUser(owner);
    if (response.statusCode != 204) _decode(response);
    clearCache();
  }

  Future<String> uploadAvatar(String path) async {
    if (path.isEmpty ||
        path.startsWith('local-media:') ||
        path.startsWith('assets/')) {
      return path;
    }
    if (await File(path).length() > 15 * 1024 * 1024) {
      throw const MediaFailure('Choose a profile photo smaller than 15 MB.');
    }
    final owner = userId;
    final item = await upload(
      path,
      'avatar-${DateTime.now().microsecondsSinceEpoch}',
      0,
      onProgress: (_) {},
    );
    final response = await _client
        .post(
          uri('/v1/profile/avatar'),
          headers: {...await headers(), 'Content-Type': 'application/json'},
          body: jsonEncode({'mediaId': item['mediaId']}),
        )
        .timeout(const Duration(seconds: 30));
    _checkUser(owner);
    _decode(response);
    clearCache();
    return 'local-media:${item['mediaId']}';
  }

  Future<void> publish(String postId, Map<String, dynamic> data) async {
    final owner = userId;
    try {
      final response = await _client
          .post(
            uri('/v1/posts/$postId/publish'),
            headers: {...await headers(), 'Content-Type': 'application/json'},
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 35));
      _checkUser(owner);
      _decode(response);
    } on MediaFailure {
      rethrow;
    } catch (_) {
      throw const MediaFailure(
        'Publication could not be confirmed. Retry this draft; it will not create a duplicate post.',
      );
    }
  }

  final _imageCache = <String, (DateTime, Uint8List)>{};
  int _cachedBytes = 0;
  void clearCache() {
    _imageCache.clear();
    _cachedBytes = 0;
  }

  Future<Uint8List> image(String id, {bool thumbnail = false}) async {
    final key = '${userId ?? ''}/$id/$thumbnail';
    final cached = _imageCache[key];
    if (cached != null && DateTime.now().difference(cached.$1).inSeconds < 60) {
      return cached.$2;
    }
    final bytes = await _loadImage(id, thumbnail: thumbnail);
    if (cached != null) {
      _cachedBytes -= cached.$2.length;
      _imageCache.remove(key);
    }
    while (_imageCache.isNotEmpty &&
        _cachedBytes + bytes.length > 24 * 1024 * 1024) {
      final removed = _imageCache.remove(_imageCache.keys.first)!;
      _cachedBytes -= removed.$2.length;
    }
    if (bytes.length <= 24 * 1024 * 1024) {
      _imageCache[key] = (DateTime.now(), bytes);
      _cachedBytes += bytes.length;
    }
    return bytes;
  }

  Future<Uint8List> _loadImage(String id, {bool thumbnail = false}) async {
    final owner = userId;
    try {
      final url = uri('/v1/media/$id${thumbnail ? '/thumbnail' : ''}');
      Future<http.Response> read(bool refresh) async {
        final auth = await headers(refresh: refresh);
        _checkUser(owner);
        final request = http.Request('GET', url)..followRedirects = false;
        request.headers.addAll(auth);
        final response = await _client
            .send(request)
            .timeout(const Duration(seconds: 25));
        return http.Response.fromStream(response)
            .timeout(const Duration(seconds: 25));
      }

      var response = await read(false);
      if (response.statusCode == 401) response = await read(true);
      _checkUser(owner);
      if (response.statusCode != 200) {
        throw const MediaFailure('Media is unavailable.');
      }
      return response.bodyBytes;
    } catch (_) {
      throw const MediaFailure(
        'Media unavailable. Check Tailscale or the local Wi-Fi connection and confirm the MacBook server is running.',
      );
    }
  }
}
