import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/brand_icons.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:dishcrave_flutter/threaded_comments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class RecordingStore extends SocialStore {
  bool fail = false;
  int calls = 0;
  @override
  void comment(FoodPost post, String text) {
    calls++;
    if (fail) throw StateError('offline');
    comments.putIfAbsent(post.id, () => []).add(text);
  }
}

void main() {
  for (final brightness in Brightness.values) {
    for (final locale in ['en', 'ar']) {
      testWidgets(
        'comment send, failure retry, focus and proportions $brightness $locale',
        (tester) async {
          tester.view.physicalSize = const Size(320, 700);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final store = RecordingStore();
          final post = FoodPost(
            id: 'qa',
            author: 'qa',
            caption: 'test',
            category: 'Pasta',
            media: 'assets/food/pasta.jpg',
          );
          await tester.pumpWidget(
            SocialScope(
              store: store,
              child: MaterialApp(
                locale: Locale(locale),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: dishcraveTheme(brightness),
                home: Scaffold(
                  body: Builder(
                    builder: (context) => TextButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => ThreadedComments(post),
                      ),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final send = find.byKey(const ValueKey('send-comment'));
          final field = find.byType(TextField);
          final l = AppLocalizations.of(tester.element(field));
          expect(tester.widget<IconButton>(send).onPressed, isNull);
          await tester.enterText(field, 'a' * 999);
          await tester.pump();
          final local = MaterialLocalizations.of(tester.element(field));
          final counter = find.text(
            '${local.formatDecimal(999)} / ${local.formatDecimal(1000)}',
          );
          expect(counter, findsOneWidget);
          await tester.enterText(field, '   ');
          await tester.pump();
          expect(counter, findsNothing);
          await tester.pump();
          expect(tester.widget<IconButton>(send).onPressed, isNull);
          await tester.enterText(field, 'اختبار comment');
          await tester.pumpAndSettle();
          expect(tester.widget<IconButton>(send).onPressed, isNotNull);
          expect(tester.getSize(send), const Size(48, 48));
          expect(
            tester.widget<Icon>(find.byIcon(Icons.arrow_upward)).color,
            dishcraveTheme(brightness).colorScheme.onPrimary,
          );
          // Holding Send must not dismiss the focused input before pointer up.
          final focus = tester.widget<TextField>(field).focusNode!;
          final pointer = await tester.startGesture(tester.getCenter(send));
          await tester.pump();
          expect(focus.hasFocus, isTrue);
          await pointer.cancel();
          store.fail = true;
          await tester.tap(send);
          await tester.pumpAndSettle();
          expect(find.text(l.sendFailure), findsOneWidget);
          expect(
            tester.widget<TextField>(field).controller!.text,
            'اختبار comment',
          );
          expect(store.comments[post.id], isNull);
          store.fail = false;
          await tester.tap(send);
          await tester.pumpAndSettle();
          expect(store.comments[post.id], ['اختبار comment']);
          expect(tester.widget<TextField>(field).controller!.text, isEmpty);
          expect(tester.widget<IconButton>(send).onPressed, isNull);
          await tester.tap(send);
          await tester.pump();
          expect(
            store.calls,
            2,
          ); // Failed write + one confirmed retry; no duplicate.
          expect(find.text('اختبار comment'), findsOneWidget);
          // A keyboard-open sheet keeps the send target inside the usable area.
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
          expect(tester.getRect(send).bottom, lessThanOrEqualTo(400));
          expect(tester.takeException(), isNull);
          tester.view.resetViewInsets();
          await tester.pumpWidget(const SizedBox());
          store.dispose();
        },
      );
    }
  }

  testWidgets(
    'brand icons stay teal inside neutral themes while filled controls inherit contrast',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dishcraveTheme(Brightness.dark),
          home: const IconTheme(
            data: IconThemeData(color: Colors.grey),
            child: Row(
              children: [
                BrandIcon(Icons.search),
                BrandIcon.foreground(Icons.send),
              ],
            ),
          ),
        ),
      );
      expect(tester.widget<Icon>(find.byIcon(Icons.search)).color, brandTeal);
      expect(tester.widget<Icon>(find.byIcon(Icons.send)).color, Colors.grey);
    },
  );

  testWidgets(
    'explicit glyph foregrounds respect the selected and disabled states',
    (tester) async {
      for (final color in [Colors.white, Colors.grey, Colors.orange]) {
        await tester.pumpWidget(
          MaterialApp(home: BrandIcon(Icons.send, color: color)),
        );
        expect(tester.widget<Icon>(find.byIcon(Icons.send)).color, color);
      }
    },
  );
}
