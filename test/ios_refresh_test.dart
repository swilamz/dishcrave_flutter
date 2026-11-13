import 'package:dishcrave_flutter/l10n/app_localizations.dart';

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dishcrave_flutter/ios_refresh.dart';
import 'package:dishcrave_flutter/entry.dart';

void main() {
  testWidgets(
    'pulling short content down reveals native spinner and refreshes',
    (tester) async {
      final complete = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: IosRefreshView(
              onRefresh: () {
                calls++;
                return complete.future;
              },
              children: const [Text('Profile content')],
            ),
          ),
        ),
      );
      final before = tester.getTopLeft(find.text('Profile content')).dy;
      final gesture = await tester.startGesture(const Offset(200, 100));
      await gesture.moveBy(const Offset(0, 400));
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('Profile content')).dy,
        greaterThan(before),
      );
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      complete.complete();
      await tester.pumpAndSettle();
    },
  );
  testWidgets('splash uses one wordmark and completes at 1.5 seconds', (
    tester,
  ) async {
    var done = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BrandSplash(onComplete: () => done = true),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(done, false);
    await tester.pump(const Duration(milliseconds: 17));
    expect(done, true);
  });
}
