import 'dart:async';
import 'dart:convert';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/restaurant_collections_repository.dart';
import 'package:dishcrave_flutter/restaurant_collections_screen.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _id = 'fixture-collection-one';
const _base = '/v1/me/restaurant-collections';

Map<String, dynamic> _entry(
  String name, {
  int revision = 1,
  bool detail = true,
}) => {
  'id': _id,
  'name': name,
  'count': 0,
  'revision': revision,
  if (detail) 'restaurantIds': [],
};

http.Response _reply(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

RestaurantCollectionsRepository _repository(
  SocialStore store,
  Stream<int> revision,
  Future<http.Response> Function(http.Request) response,
) {
  final captured = store.accountSessionVersion;
  return RestaurantCollectionsRepository(
    uid: 'viewer',
    media: LocalMediaClient(
      baseUrl: 'https://media.example.test',
      userId: () => store.profileUserId,
      token: () async => 'synthetic-identity',
      client: MockClient(response),
    ),
    isCurrent: () =>
        store.profileUserId == 'viewer' &&
        store.accountSessionVersion == captured,
    revisionChanges: revision,
    newId: () => _id,
  );
}

Widget _app(
  SocialStore store,
  RestaurantCollectionsRepository repository, {
  String locale = 'en',
}) => SocialScope(
  store: store,
  child: MaterialApp(
    locale: Locale(locale),
    theme: dishcraveTheme(Brightness.dark),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: RestaurantCollectionsScreen(repository: repository),
  ),
);

void main() {
  testWidgets('create, open, rename and delete in a compact Arabic layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = SocialStore()..profileUserId = 'viewer';
    addTearDown(store.dispose);
    var name = '';
    var revision = 1;
    final mutations = <(String, Object?)>[];
    final changes = StreamController<int>.broadcast();
    addTearDown(changes.close);
    final repository = _repository(store, changes.stream, (request) async {
      expect(request.headers['authorization'], 'Bearer synthetic-identity');
      if (request.method == 'GET') {
        return request.url.path == _base
            ? _reply({
                'collections': [
                  if (name.isNotEmpty)
                    _entry(name, revision: revision, detail: false),
                ],
                'next': null,
              })
            : _reply(_entry(name, revision: revision));
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      mutations.add((request.method, body));
      if (request.method == 'POST' || request.method == 'PATCH') {
        name = body['name'] as String;
        if (request.method == 'PATCH') revision++;
        return _reply(_entry(name, revision: revision));
      }
      name = '';
      return _reply({'deleted': true});
    });
    await tester.pumpWidget(_app(store, repository, locale: 'ar'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(RestaurantCollectionsScreen));
    final l = AppLocalizations.of(context);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(find.text(l.collectionsEmpty), findsOneWidget);
    await tester.tap(find.text(l.collectionsCreate));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'قهوة الصباح');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l.bizSave));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قهوة الصباح'));
    await tester.pumpAndSettle();
    expect(find.text(l.collectionsNoPlaces), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.collectionsRename));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'قهوة المساء');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, l.bizSave));
    await tester.pumpAndSettle();
    expect(find.text('قهوة المساء'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.collectionsDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, l.delete));
    await tester.pumpAndSettle();
    expect(find.text(l.collectionsEmpty), findsOneWidget);
    expect(mutations.map((value) => [value.$1, value.$2]).toList(), [
      [
        'POST',
        {'id': _id, 'name': 'قهوة الصباح'},
      ],
      [
        'PATCH',
        {'action': 'rename', 'expectedRevision': 1, 'name': 'قهوة المساء'},
      ],
      [
        'DELETE',
        {'expectedRevision': 2},
      ],
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'another device refreshes the list and an account switch hides pending private data',
    (tester) async {
      final changes = StreamController<int>.broadcast();
      addTearDown(changes.close);
      final store = SocialStore()..profileUserId = 'viewer';
      addTearDown(store.dispose);
      final delayed = Completer<http.Response>();
      var reads = 0;
      final repository = _repository(store, changes.stream, (_) async {
        reads++;
        if (reads == 3) return delayed.future;
        return _reply({
          'collections': [
            _entry(reads == 1 ? 'Original' : 'Renamed elsewhere'),
          ],
          'next': null,
        });
      });
      await tester.pumpWidget(_app(store, repository));
      await tester.pumpAndSettle();
      expect(find.text('Original'), findsOneWidget);
      changes.add(1);
      await tester.pumpAndSettle();
      expect(find.text('Renamed elsewhere'), findsOneWidget);
      changes.add(2);
      await tester.pump();
      store
        ..clearAccount()
        ..profileUserId = 'different-account'
        ..dismissError();
      // The in-flight reply belongs to the previous account and may arrive later.
      delayed.complete(
        _reply({
          'collections': [_entry('Old private name')],
          'next': null,
        }),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(RestaurantCollectionsScreen)),
      );
      expect(reads, 3);
      expect(find.text(l.collectionsAccountChanged), findsOneWidget);
      expect(find.text('Old private name'), findsNothing);
      expect(find.text('Renamed elsewhere'), findsNothing);
    },
  );
}
