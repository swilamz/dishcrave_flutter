// Opt-in website capture of the actual Flutter Explore screen. No Firebase,
// authenticated session, device, synthetic widgets, or system status chrome.
import 'dart:io';
import 'dart:convert';

import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/restaurant_profile_screen.dart';

import 'dart:ui' as ui;

import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Catalog extends Fake implements RestaurantProfileRepository {
  @override
  Stream<RestaurantProfileData?> restaurant(String id) {
    final json = jsonDecode(
      File('data/alexandria_restaurants.json').readAsStringSync(),
    );
    return Stream.value(
      RestaurantProfileData.public(id, {
        ...json['restaurants'].firstWhere((r) => r['id'] == id),
        'verificationStatus': 'unclaimed',
      }),
    );
  }

  @override
  Stream<List<RestaurantFeedback>> feedback(String id, int limit) =>
      Stream.value([]);
  @override
  Stream<List<FoodPost>> mentions(String id, int limit) => Stream.value([]);
  @override
  Stream<List<FoodPost>> authoredPosts(String id, int limit) =>
      Stream.value([]);
}

void main() {
  testWidgets('capture current Explore, story and restaurant views', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('dishcrave-captures-');
    debugPrint('Capture directory: ${folder.path}');
    final font = File('/System/Library/Fonts/SFNS.ttf');
    expect(font.existsSync(), isTrue, reason: 'Native system font required.');
    final bytes = ByteData.sublistView(font.readAsBytesSync());
    // flutter_tester otherwise uses Ahem. Register the host's actual San
    // Francisco system font under Flutter's iOS typography family names.
    await tester.runAsync(() async {
      for (final family in ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
        final loader = FontLoader(family)..addFont(Future.value(bytes));
        await loader.load();
      }
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    // Physical safe-area insets (62/34 logical px at 3x), without drawing
    // any operating-system status or navigation indicator.
    tester.view.padding = const FakeViewPadding(top: 186, bottom: 102);
    tester.view.viewPadding = const FakeViewPadding(top: 186, bottom: 102);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    final store = SocialStore(demoContent: true);
    addTearDown(store.dispose);
    final capture = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: capture,
        child: SocialScope(
          store: store,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: dishcraveTheme(Brightness.light),
            debugShowCheckedModeBanner: false,
            home: SocialShell(initialTab: 1, onSignOut: () async {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PhotoGrid));
    await tester.runAsync(() async {
      for (final post in seedPosts) {
        await precacheImage(
          ResizeImage(
            AssetImage(post.media),
            width: 480,
            height: 480,
            policy: ResizeImagePolicy.fit,
          ),
          context,
        );
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-pizza')), findsOneWidget);
    expect(tester.takeException(), isNull);
    Future<void> save(String name) async {
      final output = File('${folder.path}/$name.png');
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 700));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          output.writeAsBytesSync(png.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      expect(output.existsSync(), isTrue);
    }

    await save('explore');
    await tester.tap(find.byKey(const ValueKey('grid-pizza')));
    await tester.pumpAndSettle();
    await save('story');
    Future<void> noop(RestaurantProfileData _) async {}
    Navigator.of(tester.element(find.byType(Scaffold).last)).push(
      MaterialPageRoute<void>(
        builder: (_) => RestaurantProfileScreen(
          id: 'alex-delices-raml',
          repository: _Catalog(),
          onEdit: noop,
          onDashboard: noop,
          onManageMedia: noop,
          onReview: noop,
          onFollowers: noop,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await save('places');
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
