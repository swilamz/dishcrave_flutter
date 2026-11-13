import 'dart:async';
import 'package:dishcrave_flutter/app_preferences.dart';

import 'package:dishcrave_flutter/clickable_avatar.dart';
import 'package:dishcrave_flutter/brand_icons.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/public_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'avatar presses scale, have circular feedback and reject repeated activation',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClickableAvatar(
              label: 'Food lover',
              onTap: () {
                calls++;
                return pending.future;
              },
              child: const SizedBox(width: 42, height: 42),
            ),
          ),
        ),
      );
      final target = find.byType(ClickableAvatar);
      expect(tester.getSize(target).width, greaterThanOrEqualTo(44));
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
        .96,
      );
      expect(
        tester.widget<InkResponse>(find.byType(InkResponse)).customBorder,
        isA<CircleBorder>(),
      );
      await gesture.up();
      await tester.pump();
      await tester.tap(target);
      await tester.pump();
      expect(calls, 1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    },
  );
  testWidgets('grid position and tile sizes remain stable under RTL', (
    tester,
  ) async {
    final store = SocialStore();
    final posts = seedPosts.take(4).toList();
    Future<void> render(TextDirection direction) async {
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Directionality(
              textDirection: direction,
              child: Scaffold(
                body: SingleChildScrollView(child: PhotoGrid(posts)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await render(TextDirection.ltr);
    final first = tester.getRect(find.byKey(ValueKey('grid-${posts[0].id}')));
    final second = tester.getRect(find.byKey(ValueKey('grid-${posts[1].id}')));
    expect(first.size, second.size);
    expect(first.left, lessThan(second.left));
    await render(TextDirection.rtl);
    expect(tester.getRect(find.byKey(ValueKey('grid-${posts[0].id}'))), first);
    expect(tester.getRect(find.byKey(ValueKey('grid-${posts[1].id}'))), second);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets(
    'own avatar opens editable profile and rapid requests create one route',
    (tester) async {
      final store = SocialStore()..profileUserId = 'alice';
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    openUserProfile(context, 'alice');
                    openUserProfile(context, 'alice');
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.byType(PublicUserProfile), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
  testWidgets('brand glyph uses the same teal without circles in both themes', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: dishcraveTheme(brightness),
          home: const Scaffold(body: BrandIcon(Icons.comment)),
        ),
      );
      expect(tester.widget<Icon>(find.byIcon(Icons.comment)).color, brandTeal);
    }
  });
  testWidgets('reduced motion keeps avatar size stable while pressing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: ClickableAvatar(
              label: 'Avatar',
              onTap: () {},
              child: const SizedBox(width: 44, height: 44),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ClickableAvatar)),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).duration,
      Duration.zero,
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
  });
  testWidgets(
    'demo identity opens a demo profile without the public Firebase route',
    (tester) async {
      final store = SocialStore();
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => openUserProfile(context, 'demo-salma'),
                  child: const Text('Demo'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Demo'));
      await tester.pumpAndSettle();
      expect(find.byType(PublicUserProfile), findsNothing);
      expect(find.text('Demo food lover'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
  testWidgets('filled controls stay legible without icon circles', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dishcraveTheme(Brightness.dark),
        home: const Scaffold(body: BrandIcon(Icons.add, color: Colors.white)),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(BrandIcon),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    expect(tester.widget<Icon>(find.byIcon(Icons.add)).color, Colors.white);
  });
}
