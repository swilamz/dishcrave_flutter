import 'package:dishcrave_flutter/app_preferences.dart';
import 'package:dishcrave_flutter/auth.dart';
import 'package:dishcrave_flutter/data.dart';
import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dishcrave_flow_test.dart' show FakeAuth;

Widget app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: dishcraveTheme(brightness),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

void main() {
  testWidgets('signup email keeps focus on the first tap, including padding', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {})),
    );
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    // The second form field is email, after the signup name.
    final emailField = find.byType(TextFormField).at(1);
    final editable = find.descendant(
      of: emailField,
      matching: find.byType(TextField),
    );
    for (var i = 0; i < 3; i++) {
      tester.widget<TextField>(editable).focusNode!.unfocus();
      await tester.pump();
      await tester.ensureVisible(emailField);
      await tester.tapAt(
        tester.getRect(emailField).centerRight - const Offset(12, 0),
      );
      await tester.pump();
      expect(tester.widget<TextField>(editable).focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
    }
    await tester.enterText(emailField, 'hello@example.com');
    await tester.pump();
    expect(
      tester.widget<TextFormField>(emailField).controller!.text,
      'hello@example.com',
    );
  });

  testWidgets('outlined authentication labels remain readable on charcoal', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        AuthScreen(repository: FakeAuth(), onAuthenticated: (_) {}),
        brightness: Brightness.dark,
      ),
    );
    await tester.ensureVisible(find.text('Log in'));
    final paragraph = tester.renderObject<RenderParagraph>(find.text('Log in'));
    final foreground = paragraph.text.style!.color!;
    final background = dishcraveTheme(Brightness.dark).colorScheme.surface;
    final a = foreground.computeLuminance(), b = background.computeLuminance();
    final contrast = (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
    expect(contrast, greaterThanOrEqualTo(4.5));
  });

  testWidgets(
    'every selected category uses contrasting icon color in both themes',
    (tester) async {
      for (final brightness in Brightness.values) {
        for (final category in foodCategories) {
          await tester.pumpWidget(
            app(
              Scaffold(
                body: CategoryStrip(selected: category.name, onSelect: (_) {}),
              ),
              brightness: brightness,
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          final icon = tester.widget<Icon>(find.byIcon(category.icon));
          final scheme = dishcraveTheme(brightness).colorScheme;
          expect(
            icon.color,
            scheme.onTertiary,
            reason: '${category.name}, $brightness',
          );
          expect(icon.color, isNot(scheme.tertiary));
          final a = icon.color!.computeLuminance(),
              b = scheme.tertiary.computeLuminance();
          expect(
            ((a > b ? a : b) + .05) / ((a < b ? a : b) + .05),
            greaterThanOrEqualTo(3), // WCAG non-text control contrast.
          );
        }
      }
    },
  );
}
