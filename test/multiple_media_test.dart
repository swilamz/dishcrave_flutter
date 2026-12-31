import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/media_carousel.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sixItems = [
  const PostMedia('assets/food/pasta.jpg'),
  const PostMedia('/example/video.mov', video: true),
  const PostMedia('assets/food/sushi.jpg'),
  const PostMedia('/example/second.mp4', video: true),
  const PostMedia('assets/food/coffee.jpg'),
  const PostMedia('assets/food/pizza.jpg'),
];

void main() {
  test('legacy single media and six mixed media posts round trip', () async {
    final legacy = FoodPost.fromJson({
      'id': 'old',
      'author': 'me',
      'media': '/old.mov',
      'video': true,
      'caption': 'Old story',
      'category': 'Pasta',
    });
    expect(legacy.attachments.single.video, true);
    expect(legacy.attachments.single.path, '/old.mov');
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    await store.publish(
      FoodPost(
        id: 'mixed',
        author: 'me',
        attachments: sixItems,
        caption: 'A whole evening',
        category: 'Pasta',
      ),
    );
    final restored = SocialStore();
    await restored.load();
    expect(
      restored.ownPosts.single.attachments
          .map((item) => item.toJson())
          .toList(),
      sixItems.map((item) => item.toJson()).toList(),
    );
    expect(
      () => FoodPost(
        id: 'too-many',
        author: 'me',
        attachments: [...sixItems, sixItems.first],
        caption: '',
        category: 'Pasta',
      ),
      throwsArgumentError,
    );
    expect(
      () => FoodPost(
        id: 'empty',
        author: 'me',
        attachments: [],
        caption: '',
        category: 'Pasta',
      ),
      throwsArgumentError,
    );
    store.dispose();
    restored.dispose();
  });

  testWidgets(
    'picker caps at six and removal makes exactly one slot available',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final limits = <int>[];
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: CreateScreen(
                mediaPicker: (remaining) async {
                  limits.add(remaining);
                  return [...sixItems, sixItems.first];
                },
                onPublished: () {},
              ),
            ),
          ),
        ),
      );
      final preview = find.text('Preview post');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.text('Choose media').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Choose media'));
      await tester.pumpAndSettle();
      expect(find.text('6/6 · Media selected'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Limit reached'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Remove media 1'));
      await tester.pumpAndSettle();
      expect(find.text('5/6 · Media selected'), findsOneWidget);
      await tester.tap(find.text('Add more'));
      await tester.pumpAndSettle();
      expect(limits, [6, 1]);
      expect(find.text('6/6 · Media selected'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );

  testWidgets(
    'six-item post previews, publishes and reloads every attachment',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = SocialStore();
      await store.load();
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var published = false;
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: CreateScreen(
                mediaPicker: (_) async => sixItems,
                onPublished: () => published = true,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose media'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Preview post'));
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      final caption = find.widgetWithText(TextField, 'Your story');
      expect(tester.widget<TextField>(caption).focusNode!.hasFocus, isTrue);
      expect(caption.hitTestable(), findsOneWidget);
      await tester.ensureVisible(caption);
      await tester.enterText(
        find.widgetWithText(TextField, 'Your story'),
        'Six moments from our table',
      );
      await tester.scrollUntilVisible(
        find.text('Preview post'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Preview post'));
      await tester.pumpAndSettle();
      expect(find.text('One last look'), findsOneWidget);
      expect(find.text('1/6'), findsWidgets);
      await tester.ensureVisible(find.text('Publish story'));
      await tester.tap(find.text('Publish story'));
      await tester.pumpAndSettle();
      expect(published, true);
      expect(store.ownPosts.single.attachments.length, 6);
      final restored = SocialStore();
      await restored.load();
      expect(
        restored.ownPosts.single.attachments.where((item) => item.video).length,
        2,
      );
      expect(
        restored.ownPosts.single.attachments.last.path,
        'assets/food/pizza.jpg',
      );
      await tester.pumpWidget(const SizedBox());
      store.dispose();
      restored.dispose();
    },
  );

  testWidgets('carousel swipes mixed items and safely removes its last page', (
    tester,
  ) async {
    var items = List.of(sixItems);
    int? opened;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => SizedBox(
              height: 300,
              child: MediaCarousel(
                items: List.of(items),
                playVideos: false,
                onOpenVideo: (i) => opened = i,
                onRemove: (i) => update(() => items.removeAt(i)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.drag(find.byType(PageView), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/6'), findsOneWidget);
    await tester.tap(find.byTooltip('Open video'));
    expect(opened, 1);
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(PageView), const Offset(-700, 0));
      await tester.pumpAndSettle();
    }
    expect(find.text('6/6'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove media 6'));
    await tester.pumpAndSettle();
    expect(find.text('5/5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling selection leaves the current draft intact', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = SocialStore();
    await store.load();
    var calls = 0;
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CreateScreen(
              mediaPicker: (_) async => calls++ == 0 ? [sixItems.first] : [],
              onPublished: () {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose media'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add more'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add more'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('1/6 · Media selected'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
