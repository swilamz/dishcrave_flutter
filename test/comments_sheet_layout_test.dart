import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_ux_matrix_test.dart' show host, viewport;

void main() {
  for (final size in const [
    Size(320, 568),
    Size(393, 852),
    Size(1024, 768),
    Size(852, 393),
  ]) {
    testWidgets('comments resize and dismiss from the list at $size', (
      tester,
    ) async {
      viewport(tester, size);
      final store = SocialStore();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: host(
            Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => showComments(context, criticDemo),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
            locale: size.width == 320 ? const Locale('ar') : const Locale('en'),
            brightness: size.width == 320 ? Brightness.dark : Brightness.light,
            textScale: size.width == 320 ? 1.3 : 1,
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      await open();
      final close = find.byKey(const ValueKey('close-comments'));
      final handle = find.byKey(const ValueKey('comments-handle'));
      final input = find.byType(TextField);
      final list = find.byType(ListView);
      final height = size.height - tester.getTopLeft(handle).dy + 10;
      expect(height, closeTo((size.height * .55).clamp(340.0, 560.0), 1));
      expect(tester.getSize(close).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(input);
      await tester.enterText(input, 'أهلاً Dishcrave');
      final inset = size.height < 450 ? 235.0 : 300.0;
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(input).dy,
        lessThanOrEqualTo(size.height - inset),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(handle).dy,
        closeTo(size.height - height + 10, 1),
      );
      expect(find.text('أهلاً Dishcrave'), findsOneWidget);
      await tester.fling(list, const Offset(0, -190), 1100);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(handle).dy, lessThan(20));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(input, findsNothing);
      await open();
      await tester.drag(list, Offset(0, height * .44));
      await tester.pumpAndSettle();
      expect(input, findsNothing);
      await open();
      await tester.fling(handle, const Offset(0, 130), 1300);
      await tester.pumpAndSettle();
      expect(input, findsNothing);
    });
  }
}
