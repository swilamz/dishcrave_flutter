import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

typedef _Window = ({int start, int end});

/// Reviewed branch-local hours. Free-text hours are displayed separately.
class RestaurantOpeningSchedule {
  const RestaurantOpeningSchedule._(
    this._location,
    this._week,
    this._exceptions,
  );

  static const _days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  static final _clock = RegExp(r'^(\d{2}):(\d{2})$');
  static bool _initialized = false;
  final tz.Location _location;
  final Map<String, List<_Window>> _week, _exceptions;

  static RestaurantOpeningSchedule? parse(Object? raw) {
    if (raw is! Map || raw['timezone'] is! String || raw['week'] is! Map) {
      return null;
    }
    final rawWeek = raw['week'] as Map;
    final rawExceptions = raw['exceptions'] ?? const {};
    if (rawWeek.length != 7 ||
        rawExceptions is! Map ||
        rawExceptions.length > 100) {
      return null;
    }
    final week = <String, List<_Window>>{},
        exceptions = <String, List<_Window>>{};
    for (final day in _days) {
      final windows = _windows(rawWeek[day]);
      if (windows == null) return null;
      week[day] = windows;
    }
    for (final entry in rawExceptions.entries) {
      final day = entry.key;
      final windows = _windows(entry.value);
      if (day is! String || !_validDay(day) || windows == null) return null;
      exceptions[day] = windows;
    }
    if (!_initialized) {
      zones.initializeTimeZones();
      _initialized = true;
    }
    final location = tz.timeZoneDatabase.locations[raw['timezone']];
    return location == null
        ? null
        : RestaurantOpeningSchedule._(location, week, exceptions);
  }

  static bool _validDay(String text) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return false;
    final day = DateTime.tryParse(text);
    return day != null && day.toIso8601String().startsWith('${text}T');
  }

  static int? _minutes(Object? value, {bool closing = false}) {
    final match = value is String ? _clock.firstMatch(value) : null;
    if (match == null) return null;
    final hour = int.parse(match[1]!), minute = int.parse(match[2]!);
    if (hour == 24 && minute == 0 && closing) return 1440;
    return hour < 24 && minute < 60 ? hour * 60 + minute : null;
  }

  static List<_Window>? _windows(Object? raw) {
    if (raw is! List || raw.length > 8) return null;
    final windows = <_Window>[];
    for (final entry in raw) {
      if (entry is! Map) return null;
      final start = _minutes(entry['start']);
      final end = _minutes(entry['end'], closing: true);
      if (start == null || end == null || start == end) return null;
      windows.add((start: start, end: end));
    }
    return windows;
  }

  bool isOpenAt(DateTime instant) {
    final now = tz.TZDateTime.from(instant, _location);
    final minutes = now.hour * 60 + now.minute;
    final exception = _exceptions[_dateKey(now)];
    final today = exception ?? _week[_days[now.weekday - 1]]!;
    if (today.any(
      (range) =>
          minutes >= range.start &&
          (range.end < range.start || minutes < range.end),
    )) {
      return true;
    }
    // Exceptions replace windows starting on their own local date only.
    final yesterday = tz.TZDateTime(
      _location,
      now.year,
      now.month,
      now.day - 1,
    );
    final previous =
        _exceptions[_dateKey(yesterday)] ??
        _week[_days[yesterday.weekday - 1]]!;
    return previous.any(
      (range) => range.end < range.start && minutes < range.end,
    );
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
