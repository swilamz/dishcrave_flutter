import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/composer.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/media_carousel.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineStore extends SocialStore {
  @override
  void comment(FoodPost post, String text) => throw StateError('offline');
}

Future<AppLocalizations> _mount(
  WidgetTester tester,
  SocialStore store,
  String locale,
  Widget child, {
  double width = 320,
  double scale = 1.7,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 600);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    SocialScope(
      store: store,
      child: MaterialApp(
        locale: Locale(locale),
        theme: dishcraveTheme(
          locale == 'ar' ? Brightness.dark : Brightness.light,
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, body) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: body!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byWidget(child)));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final locale in ['en', 'ar']) {
    testWidgets(
      'restaurant and dish tags wrap with independent targets ($locale)',
      (tester) async {
        final calls = <String>[];
        final restaurant = locale == 'en' ? 'Pizza Minouche' : 'بيتزا مينوش';
        final dish = locale == 'en'
            ? 'Margherita small with extra cheese'
            : 'بيتزا مارجريتا صغيرة مع جبنة إضافية';
        await _mount(
          tester,
          SocialStore(),
          locale,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: PostTags(
                restaurant: restaurant,
                dish: dish,
                onRestaurant: () => calls.add('place'),
                onDish: () => calls.add('dish'),
              ),
            ),
          ),
        );
        final first = tester.getRect(find.widgetWithText(InkWell, restaurant));
        final second = tester.getRect(find.widgetWithText(InkWell, dish));
        expect(first.height, greaterThanOrEqualTo(44));
        expect(second.height, greaterThanOrEqualTo(44));
        expect(first.bottom, lessThan(second.top));
        expect(first.overlaps(second), isFalse);
        expect(
          locale == 'ar' ? first.right : first.left,
          locale == 'ar' ? 304 : 16,
        );
        await tester.tap(find.text(restaurant));
        await tester.tap(find.text(dish));
        expect(calls, ['place', 'dish']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('Home, Activity and navigation fit large text ($locale)', (
      tester,
    ) async {
      final store = SocialStore();
      store.activity.add({
        'type': 'likes',
        'text': 'A new like!',
        'read': true,
      });
      final l = await _mount(
        tester,
        store,
        locale,
        SocialShell(onSignOut: () async {}),
      );
      expect(tester.takeException(), isNull);
      final tab = find.byKey(const ValueKey('nav-Activity'));
      await tester.tap(tab);
      await tester.pumpAndSettle();
      final row = find.widgetWithText(ListTile, 'A new like!');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(row).subtitle, isNull);
      expect(find.text(l.profile), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets(
      'Six-photo composer keeps the count and limit readable ($locale)',
      (tester) async {
        final l = await _mount(
          tester,
          SocialStore(),
          locale,
          Scaffold(
            body: CreateScreen(
              mediaPicker: (_) async => [
                for (final path in [
                  'coffee',
                  'sushi',
                  'dessert',
                  'pasta',
                  'burger',
                  'pizza',
                ])
                  PostMedia('assets/food/$path.jpg'),
              ],
              onPublished: () {},
            ),
          ),
        );
        await tester.ensureVisible(find.text(l.chooseMedia));
        await tester.tap(find.text(l.chooseMedia));
        await tester.pumpAndSettle();
        expect(find.byType(MediaCarousel), findsOneWidget);
        final remove = tester.getCenter(find.byTooltip('Remove media 1'));
        final badge = tester.getCenter(find.text('1/6'));
        expect(badge.dy, closeTo(remove.dy, 1));
        expect(badge.dx > remove.dx, locale == 'en');
        final count = find.text('6/6 · ${l.dirMediaSelected}');
        final limit = find.text(l.limitReached);
        expect(tester.getSize(count).width, greaterThan(100));
        expect(tester.getRect(count).overlaps(tester.getRect(limit)), isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets('Caption label stays above hint during focus ($locale)', (
      tester,
    ) async {
      final l = await _mount(
        tester,
        SocialStore(),
        locale,
        Scaffold(body: CreateScreen(onPublished: () {})),
      );
      final field = find.widgetWithText(TextField, l.ui99);
      await tester.ensureVisible(field);
      await tester.showKeyboard(field);
      for (final ms in [16, 60, 150]) {
        await tester.pump(Duration(milliseconds: ms));
        expect(
          tester.getRect(find.text(l.ui99)).bottom,
          lessThanOrEqualTo(tester.getRect(find.text(l.ui84)).top),
        );
      }
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('Reply failure fits above a compact keyboard ($locale)', (
      tester,
    ) async {
      final store = _OfflineStore();
      final post = FoodPost(
        id: 'test',
        author: 'me',
        caption: 'Hello',
        category: 'Pizza',
        media: 'assets/food/pizza.jpg',
      );
      store.comments[post.id] = ['Good'];
      final l = await _mount(
        tester,
        store,
        locale,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showComments(context, post),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.reply).first);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 360);
      await tester.enterText(find.byType(TextField), 'Nice');
      await tester.pumpAndSettle();
      final send = find.byKey(const ValueKey('send-comment'));
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text(l.sendFailure), findsOneWidget);
      expect(tester.getBottomRight(send).dy, lessThanOrEqualTo(240));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('Follow action leaves room for the author ($locale)', (
      tester,
    ) async {
      final store = SocialStore()..following.add('reviewer');
      final post = FoodPost(
        id: 'post',
        author: 'reviewer',
        authorName: 'Alexandria',
        caption: '',
        category: 'Pizza',
        media: 'assets/food/pizza.jpg',
      );
      final l = await _mount(
        tester,
        store,
        locale,
        Scaffold(body: SingleChildScrollView(child: PostCard(post))),
      );
      final author = tester.getRect(find.text(post.authorName));
      final follow = tester.getRect(find.text(l.following));
      expect(author.width, greaterThan(150));
      expect(author.overlaps(follow), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('Tablet post respects the feed width ($locale)', (
      tester,
    ) async {
      await _mount(
        tester,
        SocialStore(),
        locale,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openPost(context, criticDemo),
              child: const Text('Open'),
            ),
          ),
        ),
        width: 1024,
        scale: 1,
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(PostCard)).width,
        lessThanOrEqualTo(640),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
