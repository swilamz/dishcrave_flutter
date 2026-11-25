import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/blocking_ui.dart';
import 'package:dishcrave_flutter/cloud_social.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef BlockSnapshot = ({List<BlockedAccount> accounts, bool cached});

class _UnusedFirestore implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Social extends CloudSocial {
  _Social() : super(_UnusedFirestore(), LocalMediaClient());

  final channels = <String, StreamController<BlockSnapshot>>{};
  final writes = <(String, String, bool)>[];
  Future<void> Function()? action;

  StreamController<BlockSnapshot> channel(String uid) => channels.putIfAbsent(
    uid,
    () => StreamController<BlockSnapshot>.broadcast(),
  );

  @override
  Stream<BlockSnapshot> blockedAccounts(String uid) => channel(uid).stream;

  @override
  Stream<({Set<String> ids, bool cached})> following(
    String uid, {
    bool restaurants = false,
  }) => const Stream.empty();

  @override
  Stream<int> followerCount(String uid) => const Stream.empty();

  @override
  Stream<int> unread(String uid) => const Stream.empty();

  @override
  Stream<List<Map<String, dynamic>>> notifications(String uid, int limit) =>
      const Stream.empty();

  @override
  Future<void> setBlock(String uid, String target, bool blocked) async {
    writes.add((uid, target, blocked));
    await action?.call();
  }

  Future<void> close() async {
    for (final stream in channels.values) {
      await stream.close();
    }
  }
}

class _Store extends SocialStore {
  _Store(this.api);
  final _Social api;

  @override
  CloudSocial get cloudSocial => api;
}

const peer = BlockedAccount(
  'peer',
  name: 'Another reviewer',
  handle: 'reviewer',
);

Widget _host(_Store store, Widget body, {String language = 'en'}) =>
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: dishcraveTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.45)),
          child: child!,
        ),
        home: body,
      ),
    );

void main() {
  for (final language in ['en', 'ar']) {
    testWidgets(
      'blocking confirms, retains retry and suppresses personal activity in $language',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = _Social();
        final store = _Store(api)..profileUserId = 'viewer';
        final failed = Completer<void>();
        api.action = () => failed.future;
        await tester.pumpWidget(
          _host(
            store,
            Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () =>
                      showBlockConfirmation(context, peer, viewerUid: 'viewer'),
                  child: const Text('Open'),
                ),
              ),
            ),
            language: language,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(AlertDialog));
        final l = AppLocalizations.of(context);
        expect(
          Directionality.of(context),
          language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(find.text(l.safetyBlockTitle(peer.name)), findsOneWidget);
        await tester.tap(find.text(l.safetyBlock));
        await tester.pump();
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(store.isBlocked(peer.id), isFalse);
        failed.completeError(const MediaFailure('Unavailable'));
        await tester.pumpAndSettle();
        expect(find.text(l.safetyBlockFailure), findsOneWidget);
        api.action = null;
        await tester.tap(find.text(l.safetyBlock));
        await tester.pumpAndSettle();
        expect(api.writes, [
          ('viewer', 'peer', true),
          ('viewer', 'peer', true),
        ]);
        expect(store.showsActor(peer.id, null), isFalse);
        expect(store.showsActor(peer.id, 'cafe'), isTrue);
        expect(
          store.showsNotification({
            'actorUid': peer.id,
            'actorRestaurantId': 'cafe',
          }),
          isFalse,
        );
        expect(find.text(l.safetyBlocked), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        store.dispose();
        await api.close();
      },
    );
  }

  testWidgets(
    'cached and server lists reconcile, and changing account seals the old screen',
    (tester) async {
      final api = _Social();
      final store = _Store(api)..profileUserId = 'viewer';
      store.connectSocial();
      await tester.pumpWidget(
        _host(store, const BlockedAccountsScreen(viewerUid: 'viewer')),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      api.channel('viewer').add((accounts: [peer], cached: true));
      await tester.pumpAndSettle();
      expect(find.text(peer.name), findsOneWidget);
      api.channel('viewer').add((accounts: [], cached: false));
      await tester.pumpAndSettle();
      expect(find.text('You haven’t blocked any accounts.'), findsOneWidget);
      api.channel('viewer').add((accounts: [peer], cached: true));
      await tester.pumpAndSettle();
      expect(find.text(peer.name), findsNothing);
      api.channel('viewer').add((accounts: [peer], cached: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unblock'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Unblock'),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.writes, [('viewer', 'peer', false)]);
      expect(find.text(peer.name), findsNothing);
      store.clearAccount();
      store.profileUserId = 'second-account';
      store.connectSocial();
      api.channel('viewer').add((accounts: [peer], cached: false));
      api.channel('second-account').add((accounts: [], cached: false));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your signed-in account changed. Reopen this screen to continue.',
        ),
        findsOneWidget,
      );
      expect(store.isBlocked(peer.id), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      store.dispose();
      await api.close();
    },
  );
}
