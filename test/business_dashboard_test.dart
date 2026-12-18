import 'dart:async';

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/business_dashboard_repository.dart';
import 'package:dishcrave_flutter/business_dashboard_screen.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime.utc(2026, 11, 15, 12);

class _Profiles extends Fake implements RestaurantProfileRepository {
  final rows = StreamController<RestaurantProfileData?>.broadcast();
  int profileCalls = 0, mentionCalls = 0, reviewCalls = 0;
  List<FoodPost> posts = [];
  List<RestaurantFeedback> reviews = [];
  bool failMentions = false;
  @override
  Stream<RestaurantProfileData?> restaurant(String id) {
    profileCalls++;
    return rows.stream.map((r) => r);
  }

  @override
  Stream<List<FoodPost>> authoredPosts(String id, int limit) =>
      Stream.value([]);
  @override
  Stream<List<FoodPost>> mentions(String id, int limit) {
    mentionCalls++;
    return failMentions
        ? Stream.error(StateError('offline'))
        : Stream.value(posts);
  }

  @override
  Stream<List<RestaurantFeedback>> feedback(String id, int limit) {
    reviewCalls++;
    return Stream.value(reviews.take(limit).toList());
  }
}

class _Repository implements BusinessDashboardRepository {
  @override
  final _Profiles profiles = _Profiles();
  final periods = <DateTime>[];
  int noteCalls = 0, taggedCalls = 0, rankedCalls = 0;
  bool failMetrics = false, failTagged = false;
  Completer<int>? pending;
  String note = '';
  @override
  Stream<BusinessMetrics> metrics(
    String id,
    DateTime since, {
    required int days,
  }) {
    periods.add(since);
    return failMetrics
        ? Stream.error(StateError('offline'))
        : Stream.value(
            const BusinessMetrics(views: 120, saves: 16, directions: 3),
          );
  }

  @override
  Future<BusinessPostCount> taggedCount(
    String id,
    DateTime since, {
    required int days,
  }) async {
    taggedCalls++;
    if (failTagged) throw StateError('offline');
    return BusinessPostCount(await (pending?.future ?? Future.value(7)), 3);
  }

  @override
  Stream<String> reviewNote(String uid, {required String restaurantId}) {
    noteCalls++;
    return Stream.value(note);
  }

  @override
  Future<List<FoodPost>> topPosts(List<FoodPost> posts) async {
    rankedCalls++;
    return posts.reversed.toList();
  }
}

Map<String, dynamic> _data({
  bool owner = true,
  bool verified = true,
  bool complete = false,
}) => {
  'name': 'Starbucks',
  'logoId': 'logo',
  'coverId': 'cover',
  'description': 'Coffee for everyone.',
  'address': 'Alexandria, Egypt',
  'hours': complete ? '8am–10pm' : '',
  'menuIds': ['menu'],
  'contactComplete': true,
  'managerUids': [owner ? 'owner' : 'another-manager'],
  'verificationStatus': verified ? 'approved' : 'pending',
  'followerCount': 1,
};
Future<void> _mount(
  WidgetTester tester,
  _Repository repo, {
  String locale = 'en',
  Brightness brightness = Brightness.light,
  double width = 402,
  double scale = 1,
  bool owner = true,
  bool verified = true,
  bool complete = false,
  List<String>? routes,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(repo.profiles.rows.close);
  Future<void> route(String name) async {
    routes?.add(name);
  }

  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(locale),
      theme: dishcraveTheme(brightness),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: BusinessDashboardScreen(
          id: 'restaurant',
          viewerUid: 'owner',
          repository: repo,
          now: () => _today,
          draftBuilder: (_) => const Text('Resume application'),
          onProfile: (_) => route('profile'),
          onEdit: (_) => route('edit'),
          onMedia: (_) => route('media'),
          onFollowers: (_) => route('followers'),
          imageBuilder: (id, fit, width) =>
              const ColoredBox(color: Color(0xffced5d1)),
          avatarBuilder: (_, name) =>
              CircleAvatar(child: Text(name.characters.first)),
          engagementBuilder: (_) => const Text('2 likes · 1 comment'),
          onPost: (_) => route('post'),
        ),
      ),
    ),
  );
  await tester.pump();
  repo.profiles.rows.add(
    RestaurantProfileData(
      'restaurant',
      _data(owner: owner, verified: verified, complete: complete),
    ),
  );
  if (repo.pending == null) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  test('all analytics share the same inclusive UTC calendar period', () {
    expect(dashboardPeriodStart(_today, 7), DateTime.utc(2026, 11, 9));
    expect(
      dashboardPeriodStart(DateTime.parse('2026-11-15T00:30:00+02:00'), 7),
      DateTime.utc(2026, 11, 8),
    );
    expect(dashboardPeriodStart(_today, 30), DateTime.utc(2026, 10, 17));
  });
  for (final locale in ['en', 'ar']) {
    for (final brightness in Brightness.values) {
      for (final width in [320.0, 430.0]) {
        testWidgets('balanced dashboard grid $locale $brightness $width', (
          tester,
        ) async {
          final repo = _Repository();
          await _mount(
            tester,
            repo,
            locale: locale,
            brightness: brightness,
            width: width,
          );
          final context = tester.element(find.byType(BusinessDashboardScreen)),
              l = AppLocalizations.of(
                tester.element(find.byType(BusinessDashboardScreen)),
              );
          expect(
            Directionality.of(context),
            locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(find.byIcon(Icons.verified), findsOneWidget);
          await _reach(
            tester,
            find.byKey(const ValueKey('dashboard-metric-directions')),
          );
          final views = tester.getRect(
            find.byKey(const ValueKey('dashboard-metric-views')),
          );
          final saves = tester.getRect(
            find.byKey(const ValueKey('dashboard-metric-saves')),
          );
          final tagged = tester.getRect(
            find.byKey(const ValueKey('dashboard-metric-tagged')),
          );
          final directions = tester.getRect(
            find.byKey(const ValueKey('dashboard-metric-directions')),
          );
          expect(views.width, closeTo(saves.width, .01));
          expect(views.top, closeTo(saves.top, .01));
          expect(views.height, closeTo(saves.height, .01));
          expect(tagged.top, closeTo(directions.top, .01));
          expect(tagged.width, closeTo(views.width, .01));
          expect(find.text('120'), findsOneWidget);
          await _reach(tester, find.text(l.bdManage));
          expect(repo.periods.length, 1);
          expect(repo.taggedCalls, 1);
          expect(repo.profiles.mentionCalls, 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  testWidgets(
    'large type keeps period choices visible and metric words intact',
    (tester) async {
      await _mount(tester, _Repository(), width: 390, scale: 2);
      final lastPeriod = find.byKey(const ValueKey('dashboard-period-90'));
      await _reach(tester, find.byKey(const ValueKey('dashboard-period-7')));
      expect(tester.getRect(lastPeriod).right, lessThanOrEqualTo(390));
      await tester.tap(lastPeriod);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(lastPeriod).selected, isTrue);
      final directions = find.byKey(
        const ValueKey('dashboard-metric-directions'),
      );
      await _reach(tester, directions);
      final label = tester.renderObject<RenderBox>(
        find.text('Directions taps'),
      );
      expect(
        label.size.width,
        greaterThanOrEqualTo(label.getMinIntrinsicWidth(double.infinity)),
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('large Arabic text stays inside cards and management rows', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(
      tester,
      repo,
      locale: 'ar',
      brightness: Brightness.dark,
      width: 320,
      scale: 2,
    );
    final l = AppLocalizations.of(
      tester.element(find.byType(BusinessDashboardScreen)),
    );
    await _reach(
      tester,
      find.byKey(const ValueKey('dashboard-metric-directions')),
    );
    await _reach(tester, find.text(l.rpManageMedia));
    expect(tester.takeException(), isNull);
  });
  testWidgets('non-manager never subscribes to private dashboard data', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, owner: false);
    final l = AppLocalizations.of(
      tester.element(find.byType(BusinessDashboardScreen)),
    );
    expect(find.text(l.bdRestricted), findsOneWidget);
    expect(repo.periods, isEmpty);
    expect(repo.noteCalls, 0);
    expect(repo.profiles.mentionCalls, 0);
    expect(repo.taggedCalls, 0);
  });
  testWidgets('missing restaurant preserves the existing application route', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, owner: false);
    repo.profiles.rows.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Resume application'), findsOneWidget);
  });
  testWidgets(
    '7/30/90 filters refresh metrics once and preserve other listeners',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, repo);
      final filterRows = {
        for (final days in [7, 30, 90])
          tester.getCenter(find.byKey(ValueKey('dashboard-period-$days'))).dy,
      };
      expect(filterRows, hasLength(1));
      for (final days in [30, 90, 7]) {
        final chip = find.byKey(ValueKey('dashboard-period-$days'));
        await _reach(tester, chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(repo.periods.last, dashboardPeriodStart(_today, days));
      }
      expect(repo.periods.length, 4);
      expect(repo.taggedCalls, 4);
      expect(repo.profiles.mentionCalls, 1);
      expect(repo.noteCalls, 1);
      await tester.tap(find.byKey(const ValueKey('dashboard-period-7')));
      await tester.pumpAndSettle();
      expect(repo.periods.length, 4);
    },
  );
  testWidgets(
    'manager routes are functional and completed profiles skip the progress panel',
    (tester) async {
      final repo = _Repository(), routes = <String>[];
      await _mount(tester, repo, routes: routes, complete: true);
      final l = AppLocalizations.of(
        tester.element(find.byType(BusinessDashboardScreen)),
      );
      expect(find.text(l.bdCompleteProfile), findsNothing);
      await tester.tap(find.text(l.rpFollowers(1)));
      await _reach(tester, find.text(l.bizProfile));
      await tester.tap(find.text(l.bizProfile));
      await tester.tap(find.text(l.bizEdit));
      await _reach(tester, find.text(l.rpManageMedia));
      await tester.tap(find.text(l.rpManageMedia));
      expect(routes, ['followers', 'profile', 'edit', 'media']);
    },
  );
  testWidgets(
    'metrics fail honestly and retry without replacing failures with zeros',
    (tester) async {
      final repo = _Repository()
        ..failMetrics = true
        ..failTagged = true;
      await _mount(tester, repo);
      final l = AppLocalizations.of(
        tester.element(find.byType(BusinessDashboardScreen)),
      );
      await _reach(
        tester,
        find.byKey(const ValueKey('dashboard-metric-directions')),
      );
      expect(find.text('0'), findsNothing);
      expect(find.text(l.retry), findsNWidgets(4));
      repo.failMetrics = false;
      repo.failTagged = false;
      await _reach(
        tester,
        find.byKey(const ValueKey('dashboard-metric-views')),
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard-metric-views')),
          matching: find.text(l.retry),
        ),
      );
      await tester.pumpAndSettle();
      await _reach(
        tester,
        find.byKey(const ValueKey('dashboard-metric-tagged')),
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard-metric-tagged')),
          matching: find.text(l.retry),
        ),
      );
      await tester.pumpAndSettle();
      await _reach(
        tester,
        find.byKey(const ValueKey('dashboard-metric-views')),
      );
      expect(find.text('120'), findsOneWidget);
      expect(find.text(l.retry), findsNothing);
    },
  );
  testWidgets('pending metric values do not pretend to be zero', (
    tester,
  ) async {
    final repo = _Repository()..pending = Completer<int>();
    await _mount(tester, repo);
    expect(find.text('0'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    repo.pending!.complete(0);
    await tester.pumpAndSettle();
    expect(find.text('0'), findsOneWidget);
  });
  testWidgets(
    'mentions, ranking, review notes and feedback use genuine records',
    (tester) async {
      final repo = _Repository(), routes = <String>[];
      repo.note = 'Please update your opening hours.';
      repo.profiles.posts = [
        FoodPost(
          id: 'post',
          author: 'mona',
          authorName: 'Mona',
          media: 'local-media:food',
          category: 'Coffee',
          caption: 'A lovely morning coffee',
          createdAt: _today.subtract(const Duration(hours: 2)),
        ),
      ];
      repo.profiles.reviews = [
        RestaurantFeedback('review', {
          'uid': 'mona',
          'name': 'Mona',
          'text': 'Lovely coffee.',
          'rating': 4,
        }),
      ];
      await _mount(tester, repo, routes: routes);
      final l = AppLocalizations.of(
        tester.element(find.byType(BusinessDashboardScreen)),
      );
      expect(find.text(repo.note), findsOneWidget);
      await _reach(tester, find.text(l.rpViewPost));
      await tester.tap(find.text(l.rpViewPost));
      expect(routes, ['post']);
      await _reach(tester, find.text(l.bizTop));
      await tester.tap(find.text(l.bizTop));
      await tester.pumpAndSettle();
      expect(repo.rankedCalls, 1);
      await tester.tap(find.text(l.bizTop));
      await tester.pumpAndSettle();
      expect(repo.rankedCalls, 1);
      await tester.tap(find.text(l.bizFeedback));
      await tester.pumpAndSettle();
      await _reach(tester, find.text('Lovely coffee.'));
      expect(tester.takeException(), isNull);
    },
  );
}
