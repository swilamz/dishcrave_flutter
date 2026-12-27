import 'package:dishcrave_flutter/feed_ranking.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:dishcrave_flutter/social_store.dart';
import 'package:flutter_test/flutter_test.dart';

FoodPost post(
  String id, {
  String category = 'Coffee',
  String? business,
  String? author,
}) => FoodPost(
  id: id,
  author: author ?? id,
  category: category,
  media: 'asset',
  caption: id,
  businessRestaurantId: business,
);
void main() {
  late SocialStore store;
  late ForYouOrder order;
  setUp(() {
    store = SocialStore()..profileUserId = 'one';
    order = ForYouOrder();
  });
  tearDown(() => store.dispose());
  List<String> ids(List<FoodPost> posts) =>
      order.present(posts, store).map((p) => p.id).toList();
  test('cold start stays chronological, ranking is bounded and stable on live changes', () {
    final rows = [for (int i = 0; i < 24; i++) post('$i')];
    expect(ids(rows), rows.map((p) => p.id));
    store.following.addAll(['2', '12']);
    expect(ids([...rows]), rows.map((p) => p.id));
    order.reset();
    final result = ids(rows);
    expect(result.first, '2');
    expect(result[12], '12');
    final replacement = post('2', category: 'Pizza');
    final update = [post('new'), ...rows.skip(1)]..[2] = replacement;
    expect(ids(update), ['new', ...result.where((id) => id != '0')]);
    expect(order.present(update, store)[1], same(replacement));
    store.following.clear();
    store.profileUserId = 'other';
    expect(ids(rows), rows.map((p) => p.id));
  });
  test('likes, saves and followed restaurants affect the next page only', () {
    final first = [post('old', category: 'Pasta')];
    expect(ids(first), ['old']);
    store.liked.add('old');
    final next = [...first, post('plain'), post('match', category: 'Pasta')];
    expect(ids(next), ['old', 'match', 'plain']);
    store.savedPosts.add('old');
    store.followedRestaurants.add('place');
    expect(
      ids([
        ...next,
        post('latest'),
        post('creator', author: 'old'),
        post('tag', business: 'place'),
      ]).skip(3),
      ['tag', 'creator', 'latest'],
    );
  });
  test(
    'no scores can bury a new post from the viewer or duplicate rows on trim',
    () {
      store.interests.add('Coffee');
      final rows = [
        post('mine', author: 'one', category: 'Pizza'),
        post('preferred'),
      ];
      expect(ids(rows), ['mine', 'preferred']);
      expect(ids([rows.last, post('tail')]), ['preferred', 'tail']);
    },
  );
}
