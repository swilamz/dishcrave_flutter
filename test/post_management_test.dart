import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/post_management.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'confirmation expires without layout shift and old posts start with options',
    (tester) async {
      final post = FoodPost(
        id: 'test-options',
        author: 'me',
        media: 'assets/food/pasta.jpg',
        caption: 'Test',
        category: 'Pasta',
      );
      confirmedPublications[post.id] = DateTime.now();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: OwnerPostOptions(post)),
        ),
      );
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      final size = tester.getSize(find.byType(OwnerPostOptions));
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Post options'), findsOneWidget);
      expect(tester.getSize(find.byType(OwnerPostOptions)), size);
      await tester.pumpWidget(const SizedBox());
      confirmedPublications.clear();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: OwnerPostOptions(post)),
        ),
      );
      expect(find.byTooltip('Post options'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
