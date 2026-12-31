import 'media_disk_cache.dart';
import 'customer_rating.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show VoidCallback, ValueNotifier, kReleaseMode;
import 'package:http/http.dart' as http;

class MediaFailure implements Exception {
  const MediaFailure(this.message, {this.code, this.statusCode});
  final int? statusCode;
  final String message;
  final String? code;
  @override
  String toString() => message;
}

typedef MediaImageRequest = ({Future<Uint8List> bytes, VoidCallback cancel});
// A warm hit can be painted in the same frame a recycled feed card mounts.
typedef FeedImageRequest = ({
  Future<Uint8List> bytes,
  VoidCallback cancel,
  Uint8List? initialBytes,
});

class _ImageDownload {
  final _abort = Completer<void>();
  Future<void> get aborted => _abort.future;
  bool get cancelled => _abort.isCompleted;
  late final Future<Uint8List> bytes;
  int subscribers = 0;

  void cancel() {
    if (!cancelled) _abort.complete();
  }
}

/// Posts store stable media IDs. The build supplies the service URL.
class LocalMediaClient {
  LocalMediaClient({
    this.diskCache,
    String? baseUrl,
    Future<String?> Function()? token,
    Future<String?> Function()? refreshToken,
    String? Function()? userId,
    http.Client? client,
    http.Client Function()? streamClient,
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
       streamClient = streamClient ?? http.Client.new,
       _uploadClient = uploadClient ?? http.Client.new;
  static final shared = LocalMediaClient(diskCache: MediaDiskCache());
  final MediaDiskCache? diskCache;
  final String baseUrl;
  final Future<String?> Function() _token;
  final Future<String?> Function() _refreshToken;
  final String? Function() _userId;
  final http.Client _client;
  final http.Client Function() streamClient;
  final http.Client Function() _uploadClient;
  String? get userId => _userId();
  int get mediaSessionVersion => _mediaSession;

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
        'Cannot reach the media service. Check your internet connection and try again.',
      );
    }
    return base.resolve(path);
  }

  Future<Map<String, String>> headers({bool refresh = false}) async {
    final id = userId, token = await (refresh ? _refreshToken() : _token());
    if (id == null || token == null || id != userId) {
      throw const MediaFailure(
        'Please sign in again before continuing.',
        statusCode: 401,
      );
    }
    return {'Authorization': 'Bearer $token'};
  }

  Future<({Uri url, Map<String, String> headers})> videoSource(
    String id, {
    bool refresh = false,
  }) async {
    final owner = _observeAccount();
    final session = _mediaSession;
    final auth = await headers(refresh: refresh);
    _checkUser(owner);
    if (session != _mediaSession) throw _mediaCancelled;
    return (url: uri('/v1/media/$id'), headers: auth);
  }

  void _checkUser(String? id) {
    if (id == null || id != userId) {
      throw const MediaFailure(
        'Account changed. Reopen your draft in the original account.',
        statusCode: 401,
      );
    }
  }

  Future<Map<String, dynamic>> socialRequest(
    String path,
    Map<String, dynamic> body, {
    String method = 'POST',
    String? expectedUid,
    bool refreshToken = false,
    Duration timeout = const Duration(seconds: 30),
    void Function()? checkSession,
  }) async {
    final owner = expectedUid ?? userId;
    _checkUser(owner);
    final request = http.Request(method, uri(path))..followRedirects = false;
    final authHeaders = await headers(refresh: refreshToken);
    _checkUser(owner);
    request.headers.addAll(authHeaders);
    if (method != 'GET' && method != 'HEAD') {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    checkSession?.call();
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(timeout),
    ).timeout(timeout);
    _checkUser(owner);
    if (response.statusCode == 204 && method == "DELETE") return {};
    return _decode(response);
  }

  Future<({int count, double? average})> customerReviewSummary(
    String restaurantId, {
    String? itemId,
    required String expectedUid,
  }) async {
    final result = await detailedReviewSummary(
      restaurantId,
      itemId: itemId,
      expectedUid: expectedUid,
    );
    return (count: result.count, average: result.average);
  }

  Future<RestaurantReviewSummary> detailedReviewSummary(
    String restaurantId, {
    String? itemId,
    required String expectedUid,
  }) async {
    final restaurant = Uri.encodeComponent(restaurantId);
    final item = itemId == null ? '' : '/items/${Uri.encodeComponent(itemId)}';
    final data = await socialRequest(
      '/v1/business/restaurants/$restaurant$item/review-summary',
      const {},
      method: 'GET',
      expectedUid: expectedUid,
      timeout: const Duration(seconds: 5),
    );
    final summary = RestaurantReviewSummary.parse(data);
    if (summary != null) return summary;
    throw const MediaFailure('The rating summary is unavailable.');
  }

  Future<Map<String, dynamic>> accountClosureStatus(String receipt) async {
    final request =
        http.Request('POST', uri('/v1/safety/account-closure/status'))
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({'receipt': receipt});
    const timeout = Duration(seconds: 15);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(timeout),
    ).timeout(timeout);
    return _decode(response);
  }

  Future<void> health() async {
    try {
      final response = await _client
          .get(uri('/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) {
        throw const MediaFailure(
          'Cannot reach the media service. Check your internet connection and try again.',
        );
      }
    } on MediaFailure {
      rethrow;
    } catch (_) {
      throw const MediaFailure(
        'Cannot reach the media server. Check your internet connection and try again.',
      );
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw MediaFailure(
        'The media server returned an unexpected response.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode >= 400) {
      throw MediaFailure(
        data['error'] as String? ?? 'Media request failed. Retry shortly.',
        code: data['errorCode'] as String?,
        statusCode: response.statusCode,
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> upload(
    String path,
    String postId,
    int slot, {
    required void Function(double) onProgress,
    String? expectedUid,
    void Function()? checkSession,
  }) async {
    final owner = expectedUid ?? userId;
    _checkUser(owner);
    checkSession?.call();
    final file = File(path), length = await File(path).length();
    if (length > 100 * 1024 * 1024) {
      throw const MediaFailure('Each video must be 100 MB or smaller.');
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      _checkUser(owner);
      checkSession?.call();
      final request = http.StreamedRequest(
        'POST',
        uri('/v1/media/upload')
            .replace(queryParameters: {'postId': postId, 'slot': '$slot'}),
      );
      request.headers.addAll(await headers());
      _checkUser(owner);
      checkSession?.call();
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
                checkSession?.call();
                sent += chunk.length;
                onProgress(sent / length);
                return chunk;
              }),
            )
            .whenComplete(() => request.sink.close());
        final response = await Future.wait([responseFuture, writeFuture])
            .timeout(const Duration(seconds: 130));
        _checkUser(owner);
        checkSession?.call();
        final result = response.first as http.Response;
        if (result.statusCode >= 500 && attempt == 0) continue;
        return _decode(result);
      } on MediaFailure {
        rethrow;
      } catch (_) {
        if (attempt == 1) {
          throw const MediaFailure(
            'Upload interrupted. Your draft is saved. Check your connection and retry.',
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

  Future<void> deletePost(String id) async {
    final owner = userId;
    final response = await _client
        .delete(uri('/v1/posts/$id'), headers: await headers())
        .timeout(const Duration(seconds: 30));
    _checkUser(owner);
    if (response.statusCode != 204) _decode(response);
    purgeImages(owner);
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
    purgeImages(owner);
    return 'local-media:${item['mediaId']}';
  }

  Future<void> publish(
    String postId,
    Map<String, dynamic> data, {
    String? expectedUid,
    void Function()? checkSession,
  }) async {
    final owner = expectedUid ?? userId;
    _checkUser(owner);
    try {
      final auth = await headers();
      _checkUser(owner);
      checkSession?.call();
      final response = await _client
          .post(
            uri('/v1/posts/$postId/publish'),
            headers: {...auth, 'Content-Type': 'application/json'},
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

  static const _imageBudget = 24 * 1024 * 1024;
  static const _imageEntryLimit = 128;
  static const _imageExpiry = Duration(minutes: 1);
  final _recentFeedMedia = <String>{};

  /// Only recently confirmed feed attachments get a longer lifetime. The
  /// normal byte and entry limits still apply, including to video posters.
  void markRecentFeedMedia(Iterable<String> ids) {
    if (_observeAccount() == null) return;
    _recentFeedMedia
      ..clear()
      ..addAll(ids);
  }

  static const _mediaCancelled = MediaFailure(
    'The media request was cancelled.',
  );
  final _imageCache = <(String, bool), (DateTime, Uint8List)>{};
  final _downloads = <(String, bool), _ImageDownload>{};
  String? _mediaOwner;
  int _mediaSession = 0;
  int _cacheVersion = 0;
  int _cachedBytes = 0;

  String? _observeAccount() {
    final owner = userId;
    if (_mediaOwner != owner) {
      clearSession();
      _mediaOwner = owner;
    }
    return owner;
  }

  void clearCache() {
    _cacheVersion++;
    _imageCache.clear();
    _cachedBytes = 0;
  }

  /// Invalidates pending downloads and cached bytes even if the same UID
  /// immediately signs back in.
  void clearSession({String? uid}) {
    final previous = _mediaOwner;
    if (previous != null) unawaited(diskCache?.clear(previous));
    if (uid != null && uid != previous) unawaited(diskCache?.clear(uid));
    _visibility = null;
    _mediaSession++;
    _mediaOwner = null;
    _recentFeedMedia.clear();
    for (final download in _downloads.values) {
      download.cancel();
    }
    _downloads.clear();
    clearCache();
  }

  final imageRevision = ValueNotifier<int>(0);
  int? _visibility;
  void visibilityChanged(String uid, int version) {
    if (version <= (_visibility ?? 0) || uid != userId) return;
    _visibility = version;
    purgeImages(uid);
  }

  void purgeImages(String? uid) {
    if (uid != null) unawaited(diskCache?.clear(uid));
    if (_mediaOwner != uid) return;
    for (final d in _downloads.values) {
      d.cancel();
    }
    _downloads.clear();
    clearCache();
    imageRevision.value++;
  }

  void evictImage(String id, {bool thumbnail = false}) {
    final uid = _mediaOwner;
    if (uid != null) unawaited(diskCache?.remove(uid, id, thumbnail));
    _downloads.remove((id, thumbnail))?.cancel();
    final removed = _imageCache.remove((id, thumbnail));
    if (removed != null) _cachedBytes -= removed.$2.length;
  }

  Future<Uint8List> image(String id, {bool thumbnail = false}) async {
    final request = requestImage(id, thumbnail: thumbnail);
    try {
      return await request.bytes;
    } finally {
      request.cancel();
    }
  }

  MediaImageRequest moderationThumbnail(
    String caseId,
    String mediaId,
    String viewer,
  ) {
    final download = _ImageDownload();
    download.bytes = _loadImage(
      mediaId,
      viewer,
      download,
      thumbnail: true,
      path:
          '/v1/safety/moderation/cases/${Uri.encodeComponent(caseId)}/thumbnails/${Uri.encodeComponent(mediaId)}',
    );
    return (bytes: download.bytes, cancel: download.cancel);
  }

  FeedImageRequest requestImage(String id, {bool thumbnail = false}) {
    final owner = _observeAccount();
    if (owner == null) {
      return (
        initialBytes: null,
        bytes: Future.error(
          const MediaFailure('Please sign in to view media.'),
        ),
        cancel: () {},
      );
    }
    final key = (id, thumbnail);
    final cached = _imageCache.remove(key);
    if (cached != null) {
      final expiry = _recentFeedMedia.contains(id)
          ? const Duration(minutes: 10)
          : _imageExpiry;
      if (DateTime.now().difference(cached.$1) < expiry) {
        // Reinserting moves the entry to the end of the LRU map.
        _imageCache[key] = cached;
        final session = _mediaSession;
        return (
          initialBytes: cached.$2,
          bytes: Future.value(cached.$2).then((bytes) {
            _checkUser(owner);
            if (session != _mediaSession) throw _mediaCancelled;
            return bytes;
          }),
          cancel: () {},
        );
      }
      _cachedBytes -= cached.$2.length;
    }
    final download = _downloads.putIfAbsent(
      key,
      () => _startImageDownload(key, owner),
    );
    download.subscribers++;
    var released = false;
    return (
      initialBytes: null,
      bytes: download.bytes,
      cancel: () {
        if (released) return;
        released = true;
        if (--download.subscribers == 0 &&
            identical(_downloads[key], download)) {
          _downloads.remove(key);
          download.cancel();
        }
      },
    );
  }

  _ImageDownload _startImageDownload((String, bool) key, String owner) {
    final (id, thumbnail) = key;
    final download = _ImageDownload();
    final version = _cacheVersion;
    download.bytes = () async {
      final measurement = developer.TimelineTask()
        ..start('media.image.download', arguments: {'thumbnail': thumbnail});
      int? bytesReceived;
      try {
        final disk = diskCache;
        if (disk != null) {
          final hit = await disk.read(
            owner,
            id,
            thumbnail,
            _recentFeedMedia.contains(id)
                ? const Duration(minutes: 10)
                : _imageExpiry,
          );
          _checkUser(owner);
          if (download.cancelled) throw _mediaCancelled;
          if (hit != null &&
              version == _cacheVersion &&
              hit.$2.length <= _imageBudget) {
            _cacheImage(key, hit.$2, hit.$1);
            return hit.$2;
          }
        }
        final bytes = await _loadImage(
          id,
          owner,
          download,
          thumbnail: thumbnail,
        );
        _checkUser(owner);
        if (download.cancelled) throw _mediaCancelled;
        if (_cacheVersion == version) {
          final checked = DateTime.now();
          _cacheImage(key, bytes, checked);
          unawaited(disk?.put(owner, id, thumbnail, bytes, checked));
        }
        bytesReceived = bytes.length;
        return bytes;
      } finally {
        if (identical(_downloads[key], download)) _downloads.remove(key);
        download.cancel();
        measurement.finish(arguments: {'bytes': bytesReceived});
      }
    }();
    return download;
  }

  void _cacheImage((String, bool) key, Uint8List bytes, DateTime checked) {
    while (_imageCache.isNotEmpty &&
        (_imageCache.length >= _imageEntryLimit ||
            _cachedBytes + bytes.length > _imageBudget)) {
      final removed = _imageCache.remove(_imageCache.keys.first)!;
      _cachedBytes -= removed.$2.length;
    }
    _imageCache[key] = (checked, bytes);
    _cachedBytes += bytes.length;
  }

  Future<Uint8List> _loadImage(
    String id,
    String owner,
    _ImageDownload download, {
    required bool thumbnail,
    String? path,
  }) async {
    const timeout = Duration(seconds: 25);
    try {
      final url = uri(path ?? '/v1/media/$id${thumbnail ? '/thumbnail' : ''}');
      Future<http.StreamedResponse> read(bool refresh) async {
        final auth = await headers(refresh: refresh);
        _checkUser(owner);
        if (download.cancelled) throw _mediaCancelled;
        final request = http.AbortableRequest(
          'GET',
          url,
          abortTrigger: download.aborted,
        )..followRedirects = false;
        request.headers.addAll(auth);
        return _client.send(request).timeout(timeout);
      }

      var response = await read(false);
      if (response.statusCode == 401) {
        await response.stream.listen(null).cancel();
        response = await read(true);
      }
      _checkUser(owner);
      if (path == null &&
          !download.cancelled &&
          (response.statusCode == 403 || response.statusCode == 404)) {
        for (final variant in [false, true]) {
          evictImage(id, thumbnail: variant);
        }
      }
      if (response.statusCode != 200 ||
          (response.contentLength ?? 0) > _imageBudget) {
        await response.stream.listen(null).cancel();
        throw const MediaFailure('Media is unavailable.');
      }
      Future<Uint8List> readBody() async {
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          if (download.cancelled) throw _mediaCancelled;
          if (bytes.length + chunk.length > _imageBudget) {
            throw const MediaFailure('Media is unavailable.');
          }
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      }

      return await readBody().timeout(timeout);
    } catch (_) {
      if (download.cancelled) throw _mediaCancelled;
      throw const MediaFailure(
        'Media unavailable. Check your internet connection and try again.',
      );
    }
  }
}
