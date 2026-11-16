import 'package:flutter/services.dart';

import 'business_menu.dart';

abstract class MenuRecognizer {
  Future<List<BusinessMenuItem>> recognize(String path);
}

class DeviceMenuRecognizer implements MenuRecognizer {
  const DeviceMenuRecognizer();
  static const channel = MethodChannel('dishcrave/menuScanner');
  @override
  Future<List<BusinessMenuItem>> recognize(String path) async {
    final rows =
        await channel.invokeListMethod<dynamic>('recognize', {'path': path}) ??
        [];
    return parseMenuLines(
      rows
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(),
    );
  }
}

String menuDigits(String value) {
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  return value
      .split('')
      .map((c) {
        final a = arabic.indexOf(c), p = persian.indexOf(c);
        return a >= 0
            ? '$a'
            : p >= 0
            ? '$p'
            : c;
      })
      .join()
      .replaceAll('٫', '.')
      .replaceAll('٬', '')
      .replaceAll('\u200f', '')
      .replaceAll('\u200e', '');
}

/// Recognizes conservative name/price pairs. Multiple size/price columns,
/// foreign currencies and ambiguous rows are left for manual review.
List<BusinessMenuItem> parseMenuLines(List<Map<String, dynamic>> observations) {
  final rows =
      observations
          .where((r) => r['text'] is String && r['x'] is num && r['y'] is num)
          .toList()
        ..sort((a, b) => (b['y'] as num).compareTo(a['y'] as num));
  final groups = <List<Map<String, dynamic>>>[];
  for (final row in rows) {
    final height = (row['height'] as num?)?.toDouble() ?? .02;
    if (groups.isNotEmpty &&
        ((groups.last.first['y'] as num) - (row['y'] as num)).abs() <
            height * .5) {
      groups.last.add(row);
    } else {
      groups.add([row]);
    }
  }
  final price = RegExp(
    r'(?:(?:EGP|LE|L\.E\.|ج\.?\s?م\.?)\s*)?(\d{1,6}(?:\.\d{1,2})?)(?:\s*(?:EGP|LE|L\.E\.|ج\.?\s?م\.?))?$',
    caseSensitive: false,
  );
  final result = <BusinessMenuItem>[], seen = <String>{};
  for (final group in groups) {
    group.sort((a, b) => (a['x'] as num).compareTo(b['x'] as num));
    // OCR often emits the price and dish in separate observations.
    final text = menuDigits(group.map((r) => r['text']).join(' ')).trim();
    if (RegExp(r'[$€£]').hasMatch(text)) continue;
    var match = price.firstMatch(text);
    String name;
    if (match != null) {
      name = text.substring(0, match.start);
    } else {
      match = RegExp(
        '^${price.pattern.substring(0, price.pattern.length - 1)}\\s+',
        caseSensitive: false,
      ).firstMatch(text);
      if (match == null) continue;
      name = text.substring(match.end);
    }
    name = name.replaceFirst(RegExp(r'[.·…\s-]+$'), '').trim();
    if (name.length < 2 ||
        name.length > 120 ||
        !RegExp(r'[A-Za-z\u0600-\u06ff]').hasMatch(name)) {
      continue;
    }
    // Never silently select one of several size prices in the same row.
    if (RegExp(r'\d').hasMatch(name)) continue;
    final amount = double.tryParse(match.group(1)!);
    if (amount == null || !amount.isFinite || amount > 1000000) continue;
    final cents = (amount * 100).round();
    final signature = '${name.toLowerCase()}:$cents';
    if (seen.add(signature)) {
      result.add(
        BusinessMenuItem(id: newMenuId(), name: name, priceCents: cents),
      );
    }
    if (result.length == 100) break;
  }
  return result;
}
