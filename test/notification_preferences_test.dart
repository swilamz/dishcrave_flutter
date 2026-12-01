import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/social_connections.dart';
import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets('notification switches on iOS $locale $brightness', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Map<String, dynamic>? values;
        final first = Completer<void>();
        final calls = <(String, bool)>[];
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            theme: dishcraveTheme(brightness)
                .copyWith(platform: TargetPlatform.iOS),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return NotificationPreferencesList(
                    values: values,
                    onChanged: (key, value) async {
                      calls.add((key, value));
                      if (values == null) await first.future;
                      setState(
                        () => values = {
                          ...notificationPreferenceDefaults,
                          ...?values,
                          key: value,
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final followers = find.byKey(const ValueKey('notification-followers'));
        final comments = find.byKey(const ValueKey('notification-comments'));
        expect(find.byType(SwitchListTile), findsNWidgets(7));
        expect(find.byType(Switch), findsNWidgets(7));
        expect(find.byType(CupertinoSwitch), findsNothing);
        expect(find.byKey(const ValueKey('notification-push')), findsNothing);
        expect(
          Directionality.of(tester.element(followers)),
          locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(tester.widget<SwitchListTile>(followers).value, isTrue);
        await tester.tap(followers);
        await tester.pump();
        expect(tester.widget<SwitchListTile>(followers).onChanged, isNull);
        expect(tester.widget<SwitchListTile>(comments).onChanged, isNotNull);
        expect(tester.widget<SwitchListTile>(followers).value, isTrue);
        first.complete();
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(followers).value, isFalse);
        expect(tester.widget<SwitchListTile>(followers).onChanged, isNotNull);
        await tester.tap(comments);
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(followers).value, isFalse);
        expect(tester.widget<SwitchListTile>(comments).value, isFalse);
        expect(calls, [('followers', false), ('comments', false)]);
        expect(values!['push'], isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
