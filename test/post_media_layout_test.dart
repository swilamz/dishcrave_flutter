import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/media_carousel.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const portrait = PostMedia('assets/food/dessert.jpg', width: 900, height: 1600);
const landscape = PostMedia('assets/food/pasta.jpg', width: 1600, height: 900);
FoodPost post(List<PostMedia> items) => FoodPost(
  id: 'foodpost',
  author: 'maya',
  category: 'Pasta',
  caption: 'Dinner',
  attachments: items,
);

Future<SocialStore> mount(
  WidgetTester tester,
  Widget child, {
  String locale = 'en',
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = SocialStore();
  await store.load();
  store.profileUserId = 'viewer';
  addTearDown(store.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(375, 812);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );
  return store;
}

void main() {
  testWidgets('composer reads display bounds from EXIF phone images', (
    tester,
  ) async {
    final result = await tester.runAsync(
      () => photoDisplaySize('test/fixtures/portrait_exif.jpg'),
    );
    expect(result, const Size(54, 96));
  });

  for (final (w, h, ratio) in [
    (9, 16, .8),
    (3, 4, .8),
    (1, 1, 1.0),
    (16, 9, 16 / 9),
    (3, 1, 1.91),
  ]) {
    testWidgets('$w:$h reserves the same card before and after image load', (
      tester,
    ) async {
      final item = PostMedia('assets/food/pasta.jpg', width: w, height: h);
      await mount(
        tester,
        ListView(
          children: [
            PostCard(post([item])),
          ],
        ),
      );
      final media = find.byType(MediaCarousel);
      final before = tester.getRect(media);
      expect(before.width / before.height, closeTo(ratio, 0.001));
      await tester.pumpAndSettle();
      expect(tester.getRect(media), before);
      expect(
        tester
            .widget<FoodImage>(
              find.descendant(of: media, matching: find.byType(FoodImage)),
            )
            .fit,
        BoxFit.cover,
      );
    });
  }
  testWidgets(
    'Arabic post detail keeps the first frame and fits later mixed media whole',
    (tester) async {
      final p = post([
        portrait,
        landscape,
        const PostMedia('demo.mp4', video: true, width: 16, height: 9),
      ]);
      await mount(
        tester,
        ListView(children: [PostCard(p, detail: true)]),
        locale: 'ar',
      );
      await tester.pumpAndSettle();
      final media = find.byType(MediaCarousel);
      final size = tester.getSize(media);
      expect(size.aspectRatio, closeTo(.8, .001));
      expect(Directionality.of(tester.element(media)), TextDirection.rtl);
      await tester.drag(media, const Offset(340, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(media), size);
      expect(
        tester
            .widget<FoodImage>(
              find.byWidgetPredicate(
                (w) => w is FoodImage && w.path == landscape.path,
              ),
            )
            .fit,
        BoxFit.contain,
      );
      expect(find.text('2/3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('single tap opens uncropped zoom, double tap only likes', (
    tester,
  ) async {
    final store = await mount(
      tester,
      ListView(
        children: [
          PostCard(post([portrait])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final media = find.byType(MediaCarousel);
    await tester.tap(media);
    await tester.pump(const Duration(milliseconds: 70));
    await tester.tap(media);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(store.liked, contains('foodpost'));
    expect(find.byType(InteractiveViewer), findsNothing);
    await tester.tap(media);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final zoom = find.byType(InteractiveViewer);
    expect(tester.widget<InteractiveViewer>(zoom).maxScale, greaterThan(1));
    expect(
      tester
          .widget<FoodImage>(
            find.descendant(of: zoom, matching: find.byType(FoodImage)),
          )
          .fit,
      BoxFit.contain,
    );
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(media, findsOneWidget);
  });

  for (final (name, first, ratio) in [
    ('portrait', portrait, .8),
    ('wide', landscape, 16 / 9),
    (
      'panorama',
      const PostMedia('assets/food/pasta.jpg', width: 3, height: 1),
      1.91,
    ),
    (
      'square',
      const PostMedia('assets/food/pasta.jpg', width: 1, height: 1),
      1.0,
    ),
    ('legacy', const PostMedia('assets/food/pasta.jpg'), 1.03),
  ]) {
    testWidgets('mixed $name media keeps the same bounds in feed and detail', (
      tester,
    ) async {
      final items = [first, portrait, landscape];
      await mount(
        tester,
        ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
          children: [
            PostCard(post(items)),
            PostCard(post(items), detail: true),
          ],
        ),
      );
      final media = find.byType(MediaCarousel);
      expect(media, findsNWidgets(2));
      final bounds = [
        for (final element in media.evaluate())
          tester.getRect(find.byWidget(element.widget)),
      ];
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        expect(bounds[i].size.aspectRatio, closeTo(ratio, .001));
        expect(tester.getRect(media.at(i)), bounds[i]);
      }
      await tester.drag(media.first, const Offset(-340, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(media.first), bounds.first);
    });
    testWidgets('composer and confirmation use the same $name crop as a post', (
      tester,
    ) async {
      await mount(
        tester,
        CreateScreen(
          mediaPicker: (_) async => [first, portrait, landscape],
          onPublished: () {},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose media'));
      await tester.pumpAndSettle();
      final media = find.byType(MediaCarousel);
      expect(tester.getSize(media).aspectRatio, closeTo(ratio, .001));
      final field = find.widgetWithText(TextField, 'Your story');
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Dinner');
      await tester.ensureVisible(find.text('Preview post'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      expect(find.text('One last look'), findsOneWidget);
      expect(tester.getSize(media.last).aspectRatio, closeTo(ratio, .001));
      await tester.pumpWidget(const SizedBox());
    });
  }
}
