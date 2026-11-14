import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/verification_email_ui.dart';

void main() {
  for (final locale in ['en', 'ar']) {
    testWidgets(
      'email lifecycle labels remain distinct in $locale and both themes',
      (tester) async {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              theme: dishcraveTheme(brightness),
              home: Builder(
                builder: (context) {
                  final l = AppLocalizations.of(context);
                  expect(
                    deliveryStatusLabel(l, 'accepted'),
                    isNot(deliveryStatusLabel(l, 'delivered')),
                  );
                  expect(
                    verificationActivityLabel(l, 'rejected'),
                    isNot(verificationActivityLabel(l, 'changes_requested')),
                  );
                  expect(
                    Directionality.of(context),
                    locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                  );
                  return Scaffold(
                    body: ListView(
                      children: [
                        for (final status in [
                          'pending',
                          'approved',
                          'rejected',
                          'changes_requested',
                        ])
                          Text(verificationActivityLabel(l, status)),
                        for (final status in [
                          'queued',
                          'blocked',
                          'accepted',
                          'delivered',
                          'failed',
                          'manual_review',
                        ])
                          Text(deliveryStatusLabel(l, status)),
                      ],
                    ),
                  );
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.text(
              locale == 'en'
                  ? 'Your business verification request is pending review.'
                  : 'طلب توثيق نشاطك التجاري قيد المراجعة.',
            ),
            findsOneWidget,
          );
        }
      },
    );
  }
}
