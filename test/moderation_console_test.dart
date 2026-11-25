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
