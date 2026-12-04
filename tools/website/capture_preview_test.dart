// Opt-in website capture of the actual Flutter Explore screen. No Firebase,
// authenticated session, device, synthetic widgets, or system status chrome.
import 'dart:io';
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

void main() {
  testWidgets('capture current demo Explore app viewport', (tester) async {
    final output = File('outputs/website-qa/v4/current-app-capture.png');
    expect(output.existsSync(), isFalse, reason: 'Never replace a capture.');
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
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
