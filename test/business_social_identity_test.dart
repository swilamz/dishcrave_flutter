import 'dart:async';

import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/profile.dart';
import 'package:dishcrave_flutter/public_profile.dart';
import 'package:dishcrave_flutter/restaurant_logo.dart';
import 'package:dishcrave_flutter/restaurant_profile_repository.dart';
import 'package:dishcrave_flutter/social_actor.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Profiles extends Fake implements RestaurantProfileRepository {
  final changes = StreamController<RestaurantProfileData?>();

  @override
  Stream<RestaurantProfileData?> restaurant(String id) {
    expect(id, 'cafe');
    return changes.stream;
  }
}

RestaurantProfileData _business({
  String name = 'Cafe Centre',
  String logo = 'original-logo',
  String status = 'approved',
  List<String> managers = const ['owner'],
  bool suspended = false,
}) => RestaurantProfileData('cafe', {
  'name': name,
  'logoId': logo,
  'verificationStatus': status,
  'managerUids': managers,
  'suspended': suspended,
});

void main() {
  testWidgets('an owner UID opens one business profile screen', (tester) async {
    final store = SocialStore()
      ..profileUserId = 'owner'
      ..accountKind = 'business';
    addTearDown(store.dispose);
    await tester.pumpWidget(
      SocialScope(
        store: store,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => openUserProfile(context, 'owner'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.byType(ProfileScreen)));
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text(l.bizProfile), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-menu')));
    await tester.pumpAndSettle();
    expect(find.text(l.editProfile), findsNothing);
    expect(find.text(l.ownerCustomerProfile), findsNothing);
  });

  test(
    'management follows server approval and current restaurant membership',
    () {
      expect(_business().canManage('owner'), isTrue);
      expect(_business(status: 'pending').canManage('owner'), isFalse);
      expect(_business(status: 'pending').discoverable, isFalse);
      expect(_business(status: 'rejected').canManage('owner'), isFalse);
      expect(_business(suspended: true).canManage('owner'), isFalse);
      expect(_business(managers: ['other']).canManage('owner'), isFalse);
      expect(_business(managers: ['other']).canManage('other'), isTrue);
    },
  );

  test('brand author and tagged restaurant stay independent on roundtrip', () {
    final post = FoodPost(
      id: 'post-sample',
      author: 'auth-uid',
      authorRestaurantId: 'cafe',
      businessRestaurantId: 'another-restaurant',
      caption: 'New menu',
      category: 'Coffee',
      media: 'local-media:picture',
    );
    final restored = FoodPost.fromJson(post.toJson());
    expect(restored.author, 'auth-uid');
    expect(restored.authorRestaurantId, 'cafe');
    expect(restored.businessRestaurantId, 'another-restaurant');
  });

  test('a branded product roundtrips without a restaurant tag', () {
    final original = FoodPost(
      id: 'branded-product',
      author: 'manager',
      authorRestaurantId: 'cafe',
      businessMenuItemId: 'flat-white',
      caption: 'New menu',
      category: 'Coffee',
      media: 'local-media:picture',
    );
    final restored = FoodPost.fromJson(original.toJson());
    expect(restored.authorRestaurantId, 'cafe');
    expect(restored.businessRestaurantId, isNull);
    expect(restored.businessMenuItemId, 'flat-white');
  });

  testWidgets(
    'business actor exposes live name and logo and never a login fallback',
    (tester) async {
      final repository = _Profiles();
      addTearDown(repository.changes.close);
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SocialActor(
            uid: 'private-login',
            name: 'Private Account Name',
            handle: 'private.handle',
            restaurantId: 'cafe',
            repository: repository,
            builder: (context, actor) => Column(
              children: [
                Text(actor.name),
                Text(actor.handle),
                if (actor.business case final restaurant?)
                  RestaurantLogo(
                    restaurant,
                    size: 40,
                    radius: 20,
                    decodeWidth: 120,
                    imageBuilder: (id, fit, width) => Text(id),
                  ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Private Account Name'), findsNothing);
      repository.changes.add(_business());
      await tester.pump();
      expect(find.text('Cafe Centre'), findsOneWidget);
      expect(find.text('original-logo'), findsOneWidget);
      repository.changes.add(
        _business(name: 'New Cafe Name', logo: 'new-logo'),
      );
      await tester.pumpAndSettle();
      expect(find.text('New Cafe Name'), findsOneWidget);
      expect(find.text('new-logo'), findsOneWidget);
      expect(find.text('original-logo'), findsNothing);
      repository.changes.add(_business(suspended: true));
      await tester.pumpAndSettle();
      expect(find.text('New Cafe Name'), findsNothing);
      expect(find.text('Private Account Name'), findsNothing);
      expect(find.text('private.handle'), findsNothing);
    },
  );
}
