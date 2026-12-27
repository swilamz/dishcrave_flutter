import 'package:dishcrave_flutter/account_closure_device.dart';
import 'package:dishcrave_flutter/menu_scan_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/food_passport.dart';
import 'package:dishcrave_flutter/food_passport_screen.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/passport_stamp.dart';

import 'passport_preview.dart' show sample;

final venue = Venue('a', {
  'name': 'Corner',
  'neighborhood': 'Gleem',
  'cuisine': 'Italian',
  'menuItems': [
    {'id': 'dish', 'name': 'Pizza'},
  ],
});
final day = DateTime(2026, 12, 3);
Widget app(
  Widget child, {
  String lang = 'en',
  double scale = 1,
  bool reduce = true,
  Brightness mode = Brightness.light,
}) => MaterialApp(
  theme: dishcraveTheme(mode),
  locale: Locale(lang),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, w) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
    child: w!,
  ),
  home: Scaffold(body: child),
);
void main() {
  test(
    'closure removes only this account’s passport and migration keys',
    () async {
      const prefixes = [
        'passport.issued.',
        'passport.v1.',
        'social.followMigration.',
        'social.pendingFollowMigration.',
      ];
      SharedPreferences.setMockInitialValues({
        for (final prefix in prefixes)
          for (final uid in ['abc', 'abcd']) '$prefix$uid': 'keep other',
        'social.state': '{"profileUserId":"abcd"}',
      });
      addTearDown(() => closingAccountsOnDevice.remove('abc'));
      await clearClosureDrafts('abc');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {
        'social.state',
        for (final prefix in prefixes) '${prefix}abcd',
      });
    },
  );

  test(
    'queued passport and menu saves cannot resurrect deleted data',
    () async {
      SharedPreferences.setMockInitialValues({
        'social.state': '{"profileUserId":"gone"}',
        'savedRestaurants': <String>['1'],
      });
      addTearDown(() => closingAccountsOnDevice.remove('gone'));
      final book = PassportBook();
      final scan = MenuScanDraftStore();
      await Future.wait([
        book.stamp('gone', PassportEntry(venue, day)),
        scan.save('gone', 'place', {}),
        clearClosureDrafts('gone'),
        book.stamp('other', PassportEntry(venue, day)),
      ]);
      expect(await book.read('gone'), isEmpty);
      expect(await scan.load('gone', 'place'), isNull);
      expect(await book.read('other'), hasLength(1));
      expect((await SharedPreferences.getInstance()).getKeys(), {
        'passport.v1.other',
      });
    },
  );

  test('uses known district in a catalog address and skips street names', () {
    expect(
      passportDistrict(
        Venue('x', {
          'address': '17 Shakour Street, Raml Station, Alexandria, Egypt',
        }),
      ),
      'Raml Station',
    );
    expect(
      passportDistrict(
        Venue('x', {'address': '67 Fouad Street, Alexandria, Egypt'}),
      ),
      isEmpty,
    );
  });
  testWidgets('marker selects a visit and opens the matching restaurant', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 1000);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final row = sample(false).entries.first;
    String? opened;
    await t.pumpWidget(
      app(
        PassportPages(
          book: FoodPassport([row]),
          initial: PassportPage.map,
          name: '@tester',
          open: (v) => opened = v.id,
          log: () {},

          onRefresh: () async {},
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey('restaurant-map-pin-${row.venue.id}')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(row.venue.name));
    await t.pumpAndSettle();
    await t.tap(find.text(row.venue.name));
    expect(opened, row.venue.id);
  });
  testWidgets(
    'profile opens private journal and returns to a stamped restaurant',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final s = SocialStore(demoContent: true)..profileUserId = 'u';
      addTearDown(s.dispose);
      s.review(1, 'Nice', 4);
      await t.pumpWidget(
        SocialScope(store: s, child: app(const PassportLink())),
      );
      await t.pumpAndSettle();
      await t.tap(find.byType(PassportLink));
      await t.pumpAndSettle();
      expect(find.byType(FoodPassportScreen), findsOneWidget);
      expect(find.byType(PassportPages), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('passport-cover')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey(PassportPage.stamps)));
      await t.pumpAndSettle();
      await t.tap(find.text('The Grill House'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open restaurant'));
      await t.pumpAndSettle();
      expect(find.byType(StampAction), findsOneWidget);
    },
  );

  test('reviews, posts and manual stamps merge on the same day, ignore other identities', () {
    final h = PassportHistory(
      venues: {'a': venue},
      reviews: [
        for (final uid in ['u', 'peer'])
          {
            'rid': 'a',
            'uid': uid,
            'itemId': 'dish',
            'rating': uid == 'u' ? 5 : 1,
            'paid': 72.50,
            'createdAt': day.toIso8601String(),
          },
        {'rid': 'a', 'uid': 'u', 'rating': 4, 'createdAt': '2026-11-30'},
      ],
      posts: [
        for (final uid in ['u', 'peer'])
          FoodPost(
            id: uid,
            author: uid,
            businessRestaurantId: 'a',
            businessMenuItemId: 'dish',
            media: 'p',
            caption: '',
            category: 'Pizza',
            createdAt: uid == 'u' ? day : DateTime(2026, 12, 19),
          ),
      ],
    );
    final b = h.journal('u', [
      PassportEntry(venue, day, dish: 'Pizza'),
      PassportEntry(
        Venue('b', {
          'name': 'B',
          'neighborhood': 'Gleem',
          'cuisine': 'Italian',
        }),
        day,
      ),
    ]);
    expect(b.stamps.length, 2);
    expect(b.dishes.single.rating, 5);
    expect(b.cuisines, {'Italian': 3});
    expect(b.areas['Gleem'], {'a', 'b'});
    expect(b.frequency['a'], 2);
    expect(b.spent, 7250);
    expect(b.unlocked(DateTime(2026, 12)), 0);
    expect(b.during(DateTime(2026, 11)).spent, isNull);
  });
  test(
    'local stamps persist by account and save once per dish per day',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repo = PassportBook();
      await Future.wait([
        for (final d in ['A', 'A', 'B'])
          repo.stamp('a', PassportEntry(venue, day, dish: d)),
      ]);
      expect(await PassportBook().read('a'), hasLength(2));
      expect(await repo.read('b'), isEmpty);
    },
  );
  testWidgets('stamp form saves Arabic amounts and rating', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = SocialStore()..profileUserId = 'u';
    addTearDown(s.dispose);
    await t.pumpWidget(
      SocialScope(
        store: s,
        child: app(StampAction(venue), lang: 'ar'),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(StampAction));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Pizza');
    await t.enterText(find.byType(TextFormField).last, '١٢٫٥٠');
    await t.ensureVisible(find.byTooltip('4 / 5'));
    await t.tap(find.byTooltip('4 / 5'));
    await t.pumpAndSettle();
    final save = find.byType(FilledButton);
    await t.ensureVisible(save);
    await t.pumpAndSettle();
    await t.tap(save);
    await t.pumpAndSettle();
    final row = (await s.passportBook.read('u')).single;
    expect(row.cents, 1250);
    expect(row.rating, 4);
  });
  testWidgets(
    'empty journal opens on identity and first action is accessible without motion',
    (t) async {
      bool logged = false;
      await t.pumpWidget(
        app(
          PassportPages(
            book: FoodPassport([]),
            name: 'Amal',
            handle: '@amal',
            log: () => logged = true,
            open: (_) {},
            onRefresh: () async {},
          ),
        ),
      );
      await t.tap(find.byKey(const ValueKey('passport-cover')));
      await t.pump();
      expect(find.text('@amal'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey(PassportPage.stamps)));
      await t.pumpAndSettle();
      expect(find.text('First stamp goes here'), findsOneWidget);
      await t.ensureVisible(find.text('Stamp your first table'));
      await t.tap(find.text('Stamp your first table'));
      expect(logged, isTrue);
    },
  );
  for (final lang in ['ar', 'en']) {
    for (final size in [
      const Size(320, 640),
      const Size(375, 812),
      const Size(844, 390),
      const Size(768, 1024),
    ]) {
      testWidgets('passport empty, stamps and panels $lang $size', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetPhysicalSize);
        var logged = false;
        Future<void> show(PassportPage? page) async {
          await t.pumpWidget(
            app(
              PassportPages(
                key: ValueKey(page),
                initial: page ?? PassportPage.stamps,
                book: page == null ? FoodPassport([]) : sample(lang == 'ar'),
                name: 'Alexandria',
                handle: '@alexandria',
                open: (_) {},
                log: () => logged = true,
                onRefresh: () async {},
              ),
              lang: lang,
              scale: size.width == 320 ? 2 : 1,
              mode: size.width == 375 ? Brightness.light : Brightness.dark,
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }

        await show(null);
        final l = AppLocalizations.of(t.element(find.byType(PassportPages)));
        await t.ensureVisible(find.text(l.passportFirstAction));
        await t.pumpAndSettle();
        await t.tap(find.text(l.passportFirstAction));
        expect(logged, isTrue);
        for (final p in PassportPage.values) {
          await show(p);
          if (p == PassportPage.id) {
            expect(
              t.widget<Text>(find.text('@alexandria')).textDirection,
              TextDirection.ltr,
            );
          }
          final tab = t.getCenter(find.byKey(ValueKey(p)));
          expect(tab.dx < size.width / 2, lang == 'ar');
        }
        expect(find.text(l.passportPostcard), findsOneWidget);
      });
    }
  }
  for (final lang in ['en', 'ar']) {
    testWidgets('hinge, stamp pagination, turn, index and close $lang', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final book = FoodPassport([
        for (int i = 0; i < 9; i++)
          PassportEntry(
            Venue('id$i', {'name': 'Spot $i'}),
            DateTime(2026, 12, 20 - i),
            dish: 'Meal $i',
          ),
      ]);
      await t.pumpWidget(
        app(
          PassportPages(
            book: book,
            name: 'Laila',
            handle: '@laila',
            open: (_) {},
            log: () {},
            onRefresh: () async {},
          ),
          lang: lang,
          reduce: false,
        ),
      );
      final cover = find.byKey(const ValueKey('passport-cover'));
      expect(cover, findsOneWidget);
      final l = AppLocalizations.of(t.element(cover));
      final distance = Offset(lang == 'en' ? -320 : 320, 0);
      await t.drag(cover, distance);
      await t.pump();
      for (int frame = 0; frame < 14; frame++) {
        await t.pump(const Duration(microseconds: 16667));
        expect(t.takeException(), isNull);
      }
      expect(find.byType(PageView), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('@laila'), findsOneWidget);
      Future<void> jump(PassportPage p) async {
        await t.tap(find.byKey(ValueKey(p)));
        await t.pumpAndSettle();
      }

      await jump(PassportPage.stamps);
      expect(find.byType(StampImprint), findsNWidgets(4));
      await t.drag(find.byType(PageView), distance);
      await t.pumpAndSettle();
      expect(find.text('Spot 4'), findsOneWidget);
      await t.drag(find.byType(PageView), distance);
      await t.pumpAndSettle();
      expect(find.text('Spot 8'), findsOneWidget);
      await jump(PassportPage.recap);
      expect(find.text(l.passportPostcard), findsOneWidget);
      await t.tap(find.byTooltip(l.passportClose));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      expect(cover, findsOneWidget);
      await t.tap(cover);
      await t.pumpAndSettle();
      expect(find.text('@laila'), findsOneWidget);
      expect(find.text('1 / 9'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets('stamp lands once and can be safely disposed mid-impact', (
    t,
  ) async {
    int done = 0, hits = 0;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate' &&
          call.arguments == 'HapticFeedbackType.mediumImpact') {
        hits++;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Future<void> show(bool reduce) async {
      await t.pumpWidget(
        app(
          StampSlam(PassportEntry(venue, day), onDone: () => done++),
          reduce: reduce,
        ),
      );
      await t.pump();
    }

    await show(false);
    await t.pump(const Duration(milliseconds: 200));
    expect(done, 0);
    expect(hits, 1);
    await t.pumpWidget(const SizedBox());
    await show(false);
    await t.pumpAndSettle();
    expect(done, 1);
    await t.pumpWidget(const SizedBox());
    await show(true);
    expect(done, 2);
    expect(hits, 3);
  });
}
