import 'dart:convert';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/moderation_console.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const row = {
  'id': 'case-1',
  'target': {'type': 'comment', 'id': 'comment-1', 'postId': 'post-1'},
  'reason': 'harassment',
  'status': 'pending',
  'createdAt': 1741000000000,
  'revision': 0,
};

Widget _app(MockClient client, {String language = 'en'}) => MaterialApp(
  locale: Locale(language),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  theme: dishcraveTheme(Brightness.dark),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.25)),
    child: child!,
  ),
  home: ModerationConsole(
    viewerUid: 'staff',
    media: LocalMediaClient(
      baseUrl: 'https://moderation.example.test',
      userId: () => 'staff',
      token: () async => 'verified-token',
      client: client,
    ),
  ),
);

http.Response _json(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets('Arabic staff can apply a verified map pin from a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final listing = {
      ...row,
      'target': {'type': 'restaurant', 'id': 'real-branch'},
      'reason': 'correction_pin',
    };
    const evidence = {'name': 'Example', 'address': 'Alexandria'};
    final requests = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/query')) {
        return _json({
          'cases': [listing],
          'next': null,
        });
      }
      if (request.url.path.endsWith('/decision')) {
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (requests.length == 1) {
          return _json({
            'errorCode': 'moderation_invalid_correction',
            'error': 'Check the coordinates.',
          }, 400);
        }
        return _json({'status': 'resolved', 'revision': 1});
      }
      return _json({
        ...listing,
        'subjectVersion': '123:456',
        'evidence': evidence,
        'currentEvidence': evidence,
        'contentState': 'active',
        if (requests.length < 2) ...{
          'applicableCorrectionKind': 'pin',
          'actions': ['approve_correction', 'reject_correction'],
          'history': [],
        } else ...{
          'status': 'resolved',
          'actions': [],
          'history': [
            {
              'action': 'approve_correction',
              'reason': requests.last['reason'],
              'actorUid': 'staff',
              'correction': {
                'before': {'latitude': 31.0, 'longitude': 29.8},
                'after': {'latitude': 31.2, 'longitude': 29.9},
              },
            },
          ],
        },
      });
    });
    await tester.pumpWidget(_app(client, language: 'ar'));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(
      tester.element(find.byType(ModerationConsole)),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder button(String label) => find.widgetWithText(FilledButton, label);
    Finder field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
    );
    Future<void> enter(String label, String value) async {
      final input = field(label);
      await tester.ensureVisible(input);
      await tester.enterText(input, value);
      await tester.pumpAndSettle();
    }

    await tap(find.text(l.bizProfile));
    await tap(button(l.correctionApplyVerified));
    final submit = button(l.correctionApplyVerified);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await enter(l.correctionLatitude, '٣١٫٢');
    await enter(l.correctionLongitude, '٢٩٫٩');
    await enter(l.correctionEvidenceUrl, 'https://example.org/listing');
    await tap(find.text(l.correctionSourceType));
    await tap(find.text(l.correctionSourceField).last);
    await tap(find.text(l.correctionConfidence));
    await tap(find.text(l.correctionConfidenceHigh).last);
    await tap(find.text(l.correctionDateChecked));
    final picker = find.byType(CalendarDatePicker);
    final date = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final calendar = tester.widget<CalendarDatePicker>(picker);
    calendar.onDateChanged(DateTime(date.year, date.month, date.day));
    await tester.pumpAndSettle();
    final material = MaterialLocalizations.of(tester.element(picker));
    await tap(find.text(material.okButtonLabel));
    await enter(l.modDecisionReason, 'راجعت بيانات الفرع');
    await tap(find.byType(CheckboxListTile));
    expect(requests, isEmpty);
    await tap(submit);
    expect(requests.single['action'], 'approve_correction');
    expect(requests.single['subjectVersion'], '123:456');
    expect(requests.single['correction'], {
      'kind': 'pin',
      'restaurantId': 'real-branch',
      'address': 'Alexandria',
      'sourceType': 'field_check',
      'confidence': 'high',
      'verified': true,
      'sourceUrl': 'https://example.org/listing',
      'checkedAt': date.toIso8601String().substring(0, 10),
      'latitude': 31.2,
      'longitude': 29.9,
    });
    await tap(button(l.correctionEditChange));
    expect(
      tester.widget<TextField>(field(l.correctionEvidenceUrl)).controller!.text,
      'https://example.org/listing',
    );
    await tap(find.byType(CheckboxListTile));
    await tap(submit);
    expect(requests, hasLength(2));
    expect(requests.last['correction'], requests.first['correction']);
    expect(requests.last['requestId'], isNot(requests.first['requestId']));
    expect(find.text(l.correctionVerifiedApplied), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'moderator inspects immutable evidence and can retry the exact decision',
    (tester) async {
      final posted = <Map<String, dynamic>>[];
      var hidden = false;
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer verified-token');
        final endpoint = request.url.path;
        if (endpoint.endsWith('/query')) {
          return _json({
            'cases': [row],
            'next': null,
          });
        }
        if (endpoint.endsWith('/decision')) {
          posted.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (posted.length == 1) {
            return _json({'error': 'Temporary failure'}, 503);
          }
          hidden = true;
          return _json({'status': 'resolved', 'revision': 1});
        }
        return _json({
          ...row,
          if (hidden) ...{'status': 'resolved', 'revision': 1},
          'evidence': {'text': 'Saved snapshot'},
          'currentEvidence': hidden ? null : {'text': 'Current comment'},
          'explanation': 'Reporter context',
          'subjectVersion': '123:456',
          'contentState': hidden ? 'hidden' : 'active',
          'actions': hidden ? ['restore'] : ['dismiss', 'resolve', 'hide'],
          'history': hidden
              ? [
                  {
                    'action': 'hide',
                    'reason': 'Policy confirmed',
                    'actorUid': 'staff',
                    'createdAt': 1741000000000,
                  },
                ]
              : [],
        });
      });
      await tester.pumpWidget(_app(client));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comment'));
      await tester.pumpAndSettle();
      expect(find.text('Saved snapshot'), findsOneWidget);
      expect(find.text('Current comment'), findsOneWidget);
      expect(find.text('Reporter context'), findsOneWidget);
      await tester.ensureVisible(find.text('Hide content'));
      await tester.tap(find.text('Hide content'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Policy confirmed');
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Confirm decision'));
      await tester.pumpAndSettle();
      expect(posted.single['subjectVersion'], '123:456');
      expect(posted.single['revision'], 0);
      expect(
        find.text('Couldn’t load or save this moderation request.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(posted, hasLength(2));
      expect(posted.first, posted.last);
      expect(find.text('Hidden for moderation'), findsOneWidget);
      expect(find.text('Restore content'), findsOneWidget);
      expect(find.textContaining('Policy confirmed'), findsOneWidget);
    },
  );

  testWidgets(
    'Arabic filters fit a compact screen and issue a bounded pending query',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final searches = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        searches.add(jsonDecode(request.body) as Map<String, dynamic>);
        return _json({'cases': [], 'next': null});
      });
      await tester.pumpWidget(_app(client, language: 'ar'));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ModerationConsole));
      final l = AppLocalizations.of(context);
      expect(Directionality.of(context), TextDirection.rtl);
      expect(searches.single, {'status': 'pending'});
      await tester.tap(find.byTooltip(l.modFilters));
      await tester.pumpAndSettle();
      expect(find.text(l.modContentType), findsOneWidget);
      expect(find.text(l.modReason), findsOneWidget);
      expect(find.text(l.modDates), findsOneWidget);
      await tester.ensureVisible(find.text(l.modApplyFilters));
      await tester.tap(find.text(l.modApplyFilters));
      await tester.pumpAndSettle();
      expect(searches, hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'backend sign-in restrictions appear without showing report content',
    (tester) async {
      final client = MockClient(
        (_) async => _json({
          'error': 'Moderator access required.',
          'errorCode': 'moderation_access_denied',
        }, 403),
      );
      await tester.pumpWidget(_app(client));
      await tester.pumpAndSettle();
      expect(find.text('Moderator access is required.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );
}
