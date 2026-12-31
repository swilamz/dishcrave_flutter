import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'local_media_client.dart';

class CommunityRow {
  CommunityRow(this.id, this._data);
  final String id;
  final Map<String, dynamic> _data;
  Map<String, dynamic> data() => _data;
}

class CommunityPage {
  CommunityPage(Map<String, dynamic> body)
    : docs = [
        for (final row in body['docs'] as List)
          CommunityRow(
            row['id'] as String,
            _decode(row['data'] as Map<String, dynamic>),
          ),
      ];
  final List<CommunityRow> docs;

  static Map<String, dynamic> _decode(Map<String, dynamic> data) {
    for (final key in ['createdAt', 'updatedAt', 'editedAt']) {
      if (data[key] case [final int seconds, final int nanos]) {
        data[key] = Timestamp(seconds, nanos);
      }
    }
    return data;
  }
}

extension CommunityReads on LocalMediaClient {
  Future<CommunityPage> communityPage(Map<String, dynamic> query) async =>
      CommunityPage(
        await socialRequest('/v1/community/read', query, expectedUid: userId),
      );

  Future<int> communityCount(Map<String, dynamic> query) async =>
      (await socialRequest(
            '/v1/community/read',
            query,
            expectedUid: userId,
          ))['count']
          as int;

  /// One authenticated subscription per mounted list. Closing the HTTP client
  /// cancels the corresponding server listeners even while the feed is idle.
  Stream<CommunityPage> watchCommunity(Map<String, dynamic> query) {
    final owner = userId, session = mediaSessionVersion;
    http.Client? client;
    Timer? retry;
    bool stopped = false;
    bool active() =>
        !stopped &&
        owner != null &&
        userId == owner &&
        session == mediaSessionVersion;
    late final StreamController<CommunityPage> output;
    Future<void> listen() async {
      if (active()) {
        final connection = client = streamClient();
        var received = false;
        try {
          final request = http.Request('POST', uri('/v1/community/watch'))
            ..followRedirects = false
            ..headers.addAll(await headers())
            ..headers['Content-Type'] = 'application/json'
            ..body = jsonEncode(query);
          if (!active()) return;
          final response = await connection
              .send(request)
              .timeout(const Duration(seconds: 30));
          if (response.statusCode != 200) {
            throw const MediaFailure('Community unavailable.');
          }
          await for (final line
              in response.stream
                  .timeout(const Duration(seconds: 45))
                  .transform(utf8.decoder)
                  .transform(const LineSplitter())) {
            if (!active()) break;
            if (line.isEmpty) continue;
            final body = jsonDecode(line) as Map<String, dynamic>;
            if (body['visibility'] case final num version) {
              visibilityChanged(owner!, version.toInt());
            }
            output.add(CommunityPage(body));
            received = true;
          }
          if (!received && active()) {
            throw const MediaFailure('Community unavailable.');
          }
        } catch (error, stack) {
          if (active()) output.addError(error, stack);
        } finally {
          connection.close();
        }
        if (active()) {
          retry = Timer(Duration(seconds: received ? 1 : 15), listen);
        }
      }
      if (!active() && !stopped) await output.close();
    }

    output = StreamController(
      onListen: listen,
      onCancel: () {
        stopped = true;
        retry?.cancel();
        client?.close();
      },
    );
    return output.stream;
  }
}
