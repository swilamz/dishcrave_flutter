import 'dart:convert';

import 'package:dishcrave_flutter/account_closure.dart';
import 'package:dishcrave_flutter/account_closure_device.dart';
import 'package:dishcrave_flutter/account_closure_service.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/menu_scan_draft.dart';
import 'package:dishcrave_flutter/profile.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _owner = 'account-owner';

class _Auth implements AccountClosureAuthentication {
  _Auth(this.methods);

  final Set<ClosureSignInMethod> methods;
  final verified = <ClosureSignInMethod>[];
  String? uid = _owner;
  String? enteredPassword, enteredCode;
  int challenges = 0;

  @override
  String? get authenticatedClosureUid => uid;

  @override
  Set<ClosureSignInMethod> closureSignInMethods(String uid) {
    expect(this.uid, uid);
    return methods;
  }

  @override
  Future<void> reauthenticateForClosure(
    String uid,
    ClosureSignInMethod method, {
    String? password,
    String? phoneChallenge,
    String? smsCode,
  }) async {
    expect(this.uid, uid);
    if (password == 'incorrect') throw StateError('Private provider error');
    if (smsCode != null) expect(phoneChallenge, 'test-challenge');
    enteredPassword = password;
    enteredCode = smsCode;
    verified.add(method);
  }

  @override
  Future<String?> sendClosurePhoneCode(String uid) async {
    expect(this.uid, uid);
    challenges++;
    return 'test-challenge';
  }
}

http.Response _json(Map<String, Object?> data, [int response = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(data)),
      response,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

final _missing = _json({'errorCode': 'closure_receipt_missing'}, 404);
final _preview = _json({'accountKind': 'personal', 'managedRestaurants': []});

AccountClosureService _service(
  _Auth auth,
  Future<http.Response> Function(http.Request request) handle,
) => AccountClosureService(
  LocalMediaClient(
    baseUrl: 'https://media.invalid',
    userId: () => auth.uid,
    token: () async => 'session-token',
    refreshToken: () async => 'updated-session-token',
    client: MockClient(handle),
  ),
);

Widget _host({
  required Widget home,
  String language = 'en',
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => MaterialApp(
  locale: Locale(language),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: dishcraveTheme(brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: home,
);

Widget _entry(AccountClosureService service, _Auth auth) {
  return AccountClosureAccess(
    service: service,
    authentication: auth,
    onAccepted: (uid, receipt) async {
      expect(uid, _owner);
      auth.uid = null;
      await service.clearReceiptOwner(receipt);
      return true;
    },
    child: _host(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                AccountClosureAccess.maybeOf(context)!.open(context, _owner),
            child: const Text('Open deletion'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _confirm(WidgetTester tester) async {
  await _tap(tester, 'Open deletion');
  await _tap(tester, 'Continue to account deletion');
  await _tap(tester, 'Delete my account');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('account settings opens the verified account closure preview', (
    tester,
  ) async {
    final auth = _Auth({ClosureSignInMethod.password});
    final store = SocialStore()..profileUserId = _owner;
    addTearDown(store.dispose);
    var previews = 0;
    final service = _service(auth, (request) async {
      expect(request.method, 'GET');
      expect(request.url.path, AccountClosureService.endpoint);
      expect(request.headers['authorization'], 'Bearer session-token');
      previews++;
      return _preview;
    });
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: AccountClosureAccess(
          service: service,
          authentication: auth,
          onAccepted: (_, _) async => false,
          child: _host(home: const DishcraveSettings()),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('Delete account'), 200);
    await _tap(tester, 'Delete account');
    expect(previews, 1);
    expect(find.text('Continue to account deletion'), findsOneWidget);
  });

  testWidgets(
    'recent-login failure prompts for the current password and retries the same receipt',
    (tester) async {
      final auth = _Auth({ClosureSignInMethod.password});
      final payloads = <Map<String, dynamic>>[];
      var finished = false;
      late AccountClosureService service;
      service = _service(auth, (request) async {
        if (request.method == 'GET') return _preview;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/status')) {
          expect(request.headers['authorization'], isNull);
          expect(auth.uid, isNull);
          expect(body, {'receipt': payloads.first['receipt']});
          return _json({'status': finished ? 'completed' : 'processing'});
        }
        expect(
          request.headers['authorization'],
          'Bearer updated-session-token',
        );
        expect(body.keys, unorderedEquals(['confirm', 'receipt']));
        expect(body['confirm'], true);
        final receipt = (await service.receipts()).single;
        expect(receipt.secret, body['receipt']);
        expect(receipt.pendingUid, _owner);
        payloads.add(body);
        if (payloads.length == 1) {
          return _json({'errorCode': 'closure_recent_login'}, 403);
        }
        return _json({'status': 'requested', 'receipt': body['receipt']});
      });
      await tester.pumpWidget(_entry(service, auth));
      await _confirm(tester);
      expect(find.text('Verify your identity'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        true,
      );
      await tester.enterText(find.byType(TextField), 'incorrect');
      await _tap(tester, 'Verify');
      expect(find.textContaining('couldn’t verify'), findsOneWidget);
      expect(payloads, hasLength(1));
      expect(find.textContaining('Private provider error'), findsNothing);
      await tester.enterText(find.byType(TextField), 'verified-password');
      await _tap(tester, 'Verify');
      expect(auth.enteredPassword, 'verified-password');
      expect(payloads, hasLength(2));
      expect(payloads.first, payloads.last);
      expect(
        find.text('Your account deletion is in progress.'),
        findsOneWidget,
      );
      expect((await service.receipts()).single.pendingUid, isNull);

      // Recreate the navigation stack while signed out and reload saved status.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _host(
          home: Scaffold(body: ClosureStatusLink(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, 'Account deletion status');
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(
        find.text('Your account deletion is in progress.'),
        findsOneWidget,
      );
      finished = true;
      await _tap(tester, 'Check status');
      expect(
        find.text('Dishcrave has completed your account deletion request.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a lost response is reconciled without a duplicate deletion request',
    (tester) async {
      final auth = _Auth({ClosureSignInMethod.google});
      String? accepted;
      var submissions = 0;
      final service = _service(auth, (request) async {
        if (request.method == 'GET') return _preview;
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/status')) {
          expect(request.headers['authorization'], isNull);
          expect(data['receipt'], accepted);
          return _json({'status': 'retrying'});
        }
        submissions++;
        accepted = data['receipt'] as String;
        throw http.ClientException('Disconnected after commit');
      });
      await tester.pumpWidget(_entry(service, auth));
      await _confirm(tester);
      expect(submissions, 1);
      expect(auth.uid, isNull);
      expect(find.textContaining('temporary issue'), findsOneWidget);
      expect(find.textContaining('has completed'), findsNothing);
    },
  );

  testWidgets(
    'an unconfirmed receipt is preserved for a retry without signing out',
    (tester) async {
      final auth = _Auth({ClosureSignInMethod.password});
      final payloads = <Object?>[];
      final service = _service(auth, (request) async {
        if (request.method == 'GET') return _preview;
        if (request.url.path.endsWith('/status')) return _missing;
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        payloads.add(payload['receipt']);
        return _json({'errorCode': 'closure_disabled'}, 503);
      });
      await tester.pumpWidget(_entry(service, auth));
      await _confirm(tester);
      expect(find.textContaining('temporarily unavailable'), findsOneWidget);
      expect(auth.uid, _owner);
      await _tap(tester, 'Continue to account deletion');
      await _tap(tester, 'Delete my account');
      expect(payloads, hasLength(2));
      expect(payloads.first, payloads.last);
      expect((await service.receipts()).single.pendingUid, _owner);
    },
  );

  testWidgets(
    'Apple verification is completed before the first request; cancellation stays safe',
    (tester) async {
      final auth = _Auth({
        ClosureSignInMethod.apple,
        ClosureSignInMethod.password,
      });
      var submits = 0;
      final service = _service(auth, (request) async {
        if (request.method == 'GET') return _preview;
        if (request.url.path.endsWith('/status')) {
          return _json({'status': 'requested'});
        }
        submits++;
        expect(auth.verified, [ClosureSignInMethod.apple]);
        final value = jsonDecode(request.body) as Map<String, dynamic>;
        return _json({'status': 'requested', 'receipt': value['receipt']});
      });
      await tester.pumpWidget(_entry(service, auth));
      await _confirm(tester);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(submits, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(submits, 0);
      expect(await service.receipts(), isEmpty);
      await _tap(tester, 'Continue to account deletion');
      await _tap(tester, 'Delete my account');
      await _tap(tester, 'Continue with Apple');
      expect(submits, 1);
      expect(find.textContaining('Cleanup is queued'), findsOneWidget);
    },
  );

  testWidgets(
    'phone reauthentication uses a new challenge and normalizes Arabic digits',
    (tester) async {
      final auth = _Auth({ClosureSignInMethod.phone});
      final service = _service(auth, (request) async {
        if (request.method == 'GET') return _preview;
        if (request.url.path.endsWith('/status')) {
          return _json({'status': 'requested'});
        }
        if (auth.verified.isEmpty) {
          return _json({'errorCode': 'closure_recent_login'}, 403);
        }
        final value = jsonDecode(request.body) as Map<String, dynamic>;
        return _json({'status': 'requested', 'receipt': value['receipt']});
      });
      await tester.pumpWidget(_entry(service, auth));
      await _confirm(tester);
      final l = AppLocalizations.of(tester.element(find.byType(AppBar).last));
      await _tap(tester, l.ui69);
      expect(auth.challenges, 1);
      await tester.enterText(find.byType(TextField), '١٢٣٤٥٦');
      await _tap(tester, 'Verify');
      expect(auth.enteredCode, '123456');
      expect(auth.verified, [ClosureSignInMethod.phone]);
    },
  );

  testWidgets(
    'Arabic business consequences fit a compact dark screen with large type',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      final auth = _Auth({ClosureSignInMethod.password});
      final service = _service(
        auth,
        (_) async => _json({
          'accountKind': 'business',
          'managedRestaurants': [
            {'name': 'المطعم الأول', 'needsManagementReview': true},
            {'name': 'المطعم الثاني', 'needsManagementReview': false},
          ],
        }),
      );
      await tester.pumpWidget(
        _host(
          home: AccountClosureScreen(
            uid: _owner,
            service: service,
            authentication: auth,
          ),
          language: 'ar',
          brightness: Brightness.dark,
          textScale: 1.6,
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AppBar));
      final l = AppLocalizations.of(context);
      expect(Directionality.of(context), TextDirection.rtl);
      await tester.scrollUntilVisible(find.text(l.closureBusinessTitle), 160);
      await tester.scrollUntilVisible(find.text(l.closureNeedsManager), 170);
      expect(find.text('المطعم الأول'), findsOneWidget);
      await tester.scrollUntilVisible(find.text(l.closureKeepsManagers), 160);
      expect(find.text('المطعم الثاني'), findsOneWidget);
      await tester.scrollUntilVisible(find.text(l.closureContinue), 160);
      await _tap(tester, l.closureContinue);
      await _tap(tester, l.cancel);
      expect(await service.receipts(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'cleanup removes only the requesting account’s local draft records',
    () async {
      final scans = MenuScanDraftStore();
      final ownPersonal = '${storyDraftPrefix(_owner)}personal';
      final ownBusiness =
          '${storyDraftPrefix(_owner)}business.shared-restaurant';
      final otherBusiness =
          '${storyDraftPrefix('other')}business.shared-restaurant';
      SharedPreferences.setMockInitialValues({
        'homeFeed.v1.$_owner': 'preview',
        'homeFeed.v1.other': 'preview',
        'mediaDraft.$_owner': '{"media":[]}',
        ownPersonal: '{"media":[]}',
        ownBusiness: '{"media":[]}',
        'mediaDraft.other': '{"media":[]}',
        otherBusiness: '{"media":[]}',
        'mediaDraftPicker': ownBusiness,
        scans.key(_owner, 'shared-restaurant'): '{"pages":[]}',
        scans.key('other', 'shared-restaurant'): '{"pages":[]}',
      });
      await clearClosureDrafts(_owner);
      addTearDown(() => closingAccountsOnDevice.remove(_owner));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('homeFeed.v1.$_owner'), false);
      expect(prefs.containsKey('homeFeed.v1.other'), true);
      expect(prefs.containsKey('mediaDraft.$_owner'), false);
      expect(prefs.containsKey(ownPersonal), false);
      expect(prefs.containsKey(ownBusiness), false);
      expect(prefs.containsKey('mediaDraft.other'), true);
      expect(prefs.containsKey(otherBusiness), true);
      expect(prefs.containsKey('mediaDraftPicker'), false);
      expect(prefs.containsKey(scans.key(_owner, 'shared-restaurant')), false);
      expect(prefs.containsKey(scans.key('other', 'shared-restaurant')), true);
    },
  );
}
