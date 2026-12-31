import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dishcrave_flutter/community_search.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';

void main() {
  testWidgets('pages deduplicate, retry the cursor and ignore old searches', (
    tester,
  ) async {
    final latePage = Completer<SearchPage<String>>();
    Widget page(
      String key,
      Future<SearchPage<String>> Function(String?) load,
    ) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: Scaffold(
        body: CommunityResults<String>(
          key: ValueKey(key),
          load: load,
          id: (s) => s,
          builder: (items) => Text(items.join(',')),
        ),
      ),
    );
    await tester.pumpWidget(page('old', (_) => latePage.future));
    final calls = <String?>[];
    await tester.pumpWidget(
      page('new', (cursor) async {
        calls.add(cursor);
        if (cursor == null) return (items: ['أ'], after: 'next');
        if (calls.length == 2) throw Exception();
        return (items: ['أ', 'ب'], after: null);
      }),
    );
    latePage.complete((items: ['stale'], after: null));
    await tester.pumpAndSettle();
    expect(find.text('stale'), findsNothing);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
    }
    expect(calls, [null, 'next', 'next']);
    expect(find.text('أ,ب'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });
}
