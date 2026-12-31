import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'account_device_writes.dart';
import 'feed_timeline.dart';
import 'social_models.dart';

/// A short-lived preview of one authenticated community response. Never use
/// these rows to authorize a media read or resume server pagination.
class HomeFeedCache {
  HomeFeedCache(this._prefs, this.uid, this.origin);

  final SharedPreferences _prefs;
  final String uid, origin;
  static String key(String uid) => 'homeFeed.v1.$uid';
  static const lifetime = Duration(minutes: 10);
  static const _limit = 12;
  static const _maxLength = 128 * 1024;
  int? _confirmedAt;

  List<FeedEntry> read() {
    try {
      final raw = _prefs.getString(key(uid));
      if (raw == null) return const [];
      if (raw.length <= _maxLength) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final saved = data['time'] as int;
        final age = DateTime.now().millisecondsSinceEpoch - saved;
        if (data['origin'] == origin &&
            age >= 0 &&
            age < lifetime.inMilliseconds) {
          final rows = <FeedEntry>[];
          for (final item in (data['rows'] as List).take(_limit)) {
            final post = FoodPost.fromJson(item['post']);
            if (post.local ||
                post.demo ||
                post.attachments.any(
                  (m) => !m.path.startsWith('local-media:'),
                )) {
              throw const FormatException();
            }
            rows.add((
              cursor: FeedCursor(item['s'], item['ns'], post.id),
              post: post,
            ));
          }
          _confirmedAt = saved;
          return rows;
        }
      }
    } catch (_) {
      // A failed or obsolete snapshot must never prevent a fresh request.
    }
    clear();
    return const [];
  }

  void save(List<FeedEntry> rows, {required bool confirmed}) {
    if (confirmed) _confirmedAt = DateTime.now().millisecondsSinceEpoch;
    if (_confirmedAt == null) return;
    if (rows.isEmpty) return clear();
    final raw = jsonEncode({
      'origin': origin,
      'time': _confirmedAt,
      'rows': [
        for (final row in rows.take(_limit))
          {
            's': row.cursor.seconds,
            'ns': row.cursor.nanoseconds,
            'post': row.post.toJson(),
          },
      ],
    });
    if (raw.length > _maxLength) return clear();
    unawaited(_write(() => _prefs.setString(key(uid), raw)));
  }

  void clear() {
    _confirmedAt = null;
    unawaited(_write(() => _prefs.remove(key(uid))));
  }

  Future<void> _write(Future<bool> Function() action) async {
    try {
      await writeAccountData(uid, () async {
        await action();
      });
    } catch (_) {
      // Storage is best effort. A failed write cannot fail a live feed.
    }
  }
}
