import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/post_widgets.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_screens.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in ['en', 'ar']) {
    testWidgets('engagement activity labels and post navigation $language', (
      tester,
    ) async {
      final store = SocialStore()..profileUserId = 'owner';
      addTearDown(store.dispose);
      store.ownPosts.add(
        FoodPost(
          id: 'example-post',
          author: 'owner',
          caption: 'Dinner',
          category: 'Pasta',
          media: 'assets/food/pasta.jpg',
        ),
      );
      for (final kind in ['likes', 'comments', 'reply']) {
        store.activity.add({
          'id': kind,
          'type': kind == 'likes' ? 'likes' : 'comments',
          'reply': kind == 'reply',
          'targetType': 'post',
          'post': 'example-post',
          'actorUid': 'peer',
          'actorName': 'Maya',
          'read': true,
        });
      }
      await tester.pumpWidget(
        SocialScope(
          store: store,
          child: MaterialApp(
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(body: ActivityScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(ActivityScreen)),
      );
      for (final label in [
        l.activityPostLike('Maya'),
        l.activityPostComment('Maya'),
        l.activityPostReply('Maya'),
      ]) {
        expect(find.text(label), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(
          tester.widget<PostCard>(find.byType(PostCard)).post.id,
          'example-post',
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
      }
    });
  }
}
