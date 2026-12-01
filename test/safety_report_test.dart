import 'dart:async';
import 'dart:convert';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/safety_report.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Widget host(
  Widget child, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: dishcraveTheme(brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.4)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('report targets use canonical typed records and parents', () {
    final targets = [
      const ReportTarget.post('post'),
      const ReportTarget.comment('reply', 'post'),
      const ReportTarget.profile('user'),
      const ReportTarget.restaurant('restaurant'),
      const ReportTarget.restaurantReview('author', 'restaurant'),
      const ReportTarget.itemReview('review', 'restaurant', 'item'),
    ];
    expect(targets.map((target) => target.toJson()).toList(), [
      {'type': 'post', 'id': 'post'},
      {'type': 'comment', 'id': 'reply', 'postId': 'post'},
      {'type': 'profile', 'id': 'user'},
      {'type': 'restaurant', 'id': 'restaurant'},
      {
        'type': 'restaurant_review',
        'id': 'author',
        'restaurantId': 'restaurant',
      },
      {
        'type': 'item_review',
        'id': 'review',
        'restaurantId': 'restaurant',
        'itemId': 'item',
      },
    ]);
  });

  for (final language in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'restaurant reasons and large text fit $language $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final reported = <String>[];
          await tester.pumpWidget(
            host(
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showSafetyReport(
                    context,
                    ReportType.restaurant,
                    (reason, _) async {
                      reported.add(reason);
                    },
                  ),
                  child: const Text('Open'),
                ),
              ),
              language: language,
              brightness: brightness,
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final reportContext = tester.element(find.byType(RadioGroup<String>));
          final strings = AppLocalizations.of(reportContext);
          expect(
            Directionality.of(reportContext),
            language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(find.text(strings.safetyReportRestaurant), findsOneWidget);
          expect(find.text(strings.safetyReasonBusiness), findsOneWidget);
          expect(find.text(strings.safetyReasonReview), findsNothing);
          expect(find.text(strings.safetyReasonHarassment), findsNothing);
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          await tapVisible(tester, find.text(strings.safetyReasonBusiness));
          await tapVisible(tester, find.text(strings.safetySendReport));
          expect(reported, ['misleading_business']);
          expect(find.text(strings.safetyReportReceived), findsOneWidget);
          expect(find.text('Open'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'failure preserves explanation and selection, disables duplicate sends and retries',
    (tester) async {
      final first = Completer<void>();
      final sent = <(String, String)>[];
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showSafetyReport(
                context,
                ReportType.itemReview,
                (reason, explanation) {
                  sent.add((reason, explanation));
                  return sent.length == 1 ? first.future : Future.value();
                },
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Fake or fraudulent review'));
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.enterText(field, '  I saw a duplicate review  ');
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(find.text('Sending report…'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(sent, [('fake_review', 'I saw a duplicate review')]);
      first.completeError(
        const MediaFailure('Rate limited', code: 'report_limit'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('You’ve reached the daily report limit. Try again later.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(field).controller!.text,
        '  I saw a duplicate review  ',
      );
      expect(
        tester
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        'fake_review',
      );
      await tapVisible(tester, find.text('Send report'));
      expect(sent, List.filled(2, ('fake_review', 'I saw a duplicate review')));
      expect(find.text('Report received for review.'), findsOneWidget);
    },
  );

  for (final (language, message) in [
    ('en', "You can't report your own account or content."),
    ('ar', 'لا يمكنك الإبلاغ عن حسابك أو المحتوى الخاص بك.'),
  ]) {
    testWidgets(
      'a rejected self-report displays the localized error in $language',
      (tester) async {
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showSafetyReport(
                  context,
                  ReportType.post,
                  (_, _) async => throw const MediaFailure(
                    'This report is not allowed.',
                    code: 'self_report_not_allowed',
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
            language: language,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final strings = AppLocalizations.of(
          tester.element(find.byType(RadioGroup<String>)),
        );
        await tapVisible(tester, find.text(strings.safetyReasonPrivacy));
        await tapVisible(tester, find.text(strings.safetySendReport));
        expect(find.text(message), findsOneWidget);
        expect(find.text(strings.safetyReportReceived), findsNothing);
      },
    );
  }

  testWidgets('account switch permanently invalidates an open report sheet', (
    tester,
  ) async {
    var uid = 'viewer';
    final store = SocialStore()..profileUserId = uid;
    addTearDown(store.dispose);
    final requests = <http.Request>[];
    final media = LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => uid,
      token: () async => 'test-identity',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('{"received":true}', 200);
      }),
    );
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: host(
          Builder(
            builder: (context) => SafetyReportMenu(
              target: const ReportTarget.comment('reply', 'post'),
              authorUid: 'comment-author',
              media: media,
              viewerUid: SocialScope.of(context).profileUserId!,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Privacy violation'));
    uid = 'second-viewer';
    store
      ..clearAccount()
      ..profileUserId = uid
      ..dismissError();
    await tester.pumpAndSettle();
    final strings = AppLocalizations.of(
      tester.element(find.byType(RadioGroup<String>)),
    );
    expect(requests, isEmpty);
    expect(find.text(strings.safetyBlockAccountChanged), findsOneWidget);
    final send = find.widgetWithText(FilledButton, strings.safetySendReport);
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    uid = 'viewer';
    store
      ..clearAccount()
      ..profileUserId = uid
      ..dismissError();
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tapVisible(tester, find.byIcon(Icons.close));
    await tapVisible(tester, find.byTooltip('More actions'));
    await tapVisible(tester, find.text('Report'));
    await tapVisible(tester, find.text('Privacy violation'));
    await tapVisible(tester, find.text('Send report'));
    expect(requests.single.url.path, '/v1/safety/reports');
    expect(jsonDecode(requests.single.body), {
      'target': {'type': 'comment', 'id': 'reply', 'postId': 'post'},
      'reason': 'privacy',
    });
    expect(find.text('Report received for review.'), findsOneWidget);
  });

  testWidgets(
    'an Arabic correction requires details and sends the canonical restaurant ID',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = SocialStore()..profileUserId = 'viewer';
      addTearDown(store.dispose);
      final requests = <http.Request>[];
      final media = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'viewer',
        token: () async => 'test-identity',
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('{"received":true}', 200);
        }),
      );
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => suggestRestaurantCorrection(
                  context,
                  'canonical-cafe',
                  media: media,
                ),
                child: const Text('Open'),
              ),
            ),
            language: 'ar',
            brightness: Brightness.dark,
          ),
        ),
      );
      await tapVisible(tester, find.text('Open'));
      final picker = find.byType(DropdownButtonFormField<String>);
      final context = tester.element(picker);
      final l = AppLocalizations.of(context);
      expect(Directionality.of(context), TextDirection.rtl);
      await tapVisible(tester, picker);
      await tapVisible(tester, find.text(l.correctionAddress).last);
      final send = find.widgetWithText(FilledButton, l.correctionSend);
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      await tester.enterText(
        find.byType(TextField),
        'المدخل في الشارع الجانبي',
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, send);
      expect(requests.single.url.path, '/v1/safety/reports');
      expect(jsonDecode(requests.single.body), {
        'target': {'type': 'restaurant', 'id': 'canonical-cafe'},
        'reason': 'correction_address',
        'explanation': 'المدخل في الشارع الجانبي',
      });
      expect(find.text(l.correctionReceived), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
