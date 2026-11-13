import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/menu_scanner.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

void main() {
  test(
    'self-follow cannot be added and legacy self-follow is removed on restore',
    () async {
      SharedPreferences.setMockInitialValues({
        'social.state': jsonEncode({
          'profileUserId': 'alice',
          'following': ['alice', 'me', 'bob'],
        }),
      });
      final s = SocialStore();
      await s.load();
      expect(s.following, {'bob'});
      s.toggle(s.following, 'alice');
      s.toggle(s.following, 'me');
      expect(s.following, {'bob'});
      s.toggle(s.following, 'carol');
      expect(s.following, {'bob', 'carol'});
      s.dispose();
    },
  );
  testWidgets('scanner rejects reviewer access even when opened directly', (
    tester,
  ) async {
    final store = SocialStore()..accountKind = 'reviewer';
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MenuScannerScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.text('Take a photo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
