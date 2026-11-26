import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/brand_icons.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/media_carousel.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/relative_time.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('relative timestamps derive from dates and survive serialization', () {
    final now = DateTime(2026, 11, 12, 12);
    expect(relativeTime(now, now: now), 'Just now');
    expect(
      relativeTime(now.subtract(const Duration(minutes: 5)), now: now),
      '5 minutes ago',
    );
    expect(
      relativeTime(now.subtract(const Duration(hours: 3)), now: now),
      '3 hours ago',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 1)), now: now),
      'Yesterday',
    );
    expect(
      relativeTime(now.subtract(const Duration(days: 4)), now: now),
      '4 days ago',
    );
    expect(relativeTime(DateTime(2026, 11, 1), now: now), 'Nov 1');
    final post = FoodPost.fromJson(criticDemo.toJson());
    expect(post.createdAt, criticDemo.createdAt?.toUtc());
    expect(post.authorName, 'Nadia Mansour');
    expect(post.attachments.length, 3);
    expect(post.demo, true);
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'double-tapping post media shows the brand teal heart in $brightness',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final store = SocialStore();
        addTearDown(store.dispose);
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          SocialScope(
            store: store,
            child: MaterialApp(
              theme: dishcraveTheme(brightness),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: SingleChildScrollView(child: PostCard(criticDemo)),
              ),
            ),
          ),
        );
        final media = find.byType(MediaCarousel);
        await tester.tap(media);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tap(media);
        await tester.pump();
        final heart = find.byWidgetPredicate(
          (widget) =>
              widget is Icon &&
              widget.icon == Icons.favorite &&
              widget.size == 90,
        );
        final animation = find.ancestor(
          of: heart,
          matching: find.byType(AnimatedOpacity),
        );
        expect(tester.widget<Icon>(heart).color, brandTeal);
        expect(tester.widget<AnimatedOpacity>(animation).opacity, 1);
        await tester.pump(const Duration(milliseconds: 650));
        expect(tester.widget<AnimatedOpacity>(animation).opacity, 0);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('all four post actions have equal centers and 48-point targets', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    for (final width in [320.0, 393.0, 430.0]) {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(child: PostCard(criticDemo)),
            ),
          ),
        ),
      );
      await tester.pump();
      final targets = [
        'Like post',
        'Comment on post',
        'Share post',
        'Save post',
      ].map(find.byTooltip).toList();
      final y = tester.getCenter(targets.first).dy;
      for (final target in targets) {
        expect(tester.getSize(target), const Size(48, 48));
        expect(tester.getCenter(target).dy, y);
      }
      expect(
        tester.getCenter(targets[1]).dx - tester.getCenter(targets[0]).dx,
        48,
      );
      expect(
        tester.getCenter(targets[2]).dx - tester.getCenter(targets[1]).dx,
        48,
      );
      expect(
        tester.getCenter(targets[3]).dx,
        greaterThan(tester.getCenter(targets[2]).dx),
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  testWidgets(
    'reply focuses input, accepts Arabic, retains text and stays above keyboard',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showComments(context, criticDemo),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reply').first);
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, true);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Looks lovely — الأكل جميل');
      expect(
        tester.getBottomRight(find.byTooltip('Send comment')).dy,
        lessThanOrEqualTo(852 - 336),
      );
      await tester.tap(find.byTooltip('Send comment'));
      await tester.pumpAndSettle();
      expect(find.text('Looks lovely — الأكل جميل'), findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, true);
      await tester.tap(find.byTooltip('Like comment').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Unlike comment'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
}
