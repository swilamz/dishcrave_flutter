import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dishcrave_flutter/firestore_posts.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter_test/flutter_test.dart';

class _Db extends Fake implements FirebaseFirestore {}

void main() {
  test('server and cached posts retain dimensions with legacy fallback', () {
    final posts = FirestorePosts(firestore: _Db());
    final decoded = posts.decode('post', {
      'media': [
        {
          'mediaId': 'a',
          'mediaType': 'video',
          'width': 1080,
          'height': 1920,
          'durationMs': 12500,
        },
        {'mediaId': 'b', 'mediaType': 'image'},
        {'mediaId': 'c', 'mediaType': 'image', 'width': -1, 'height': 0},
      ],
    });
    final saved = FoodPost.fromJson(decoded.toJson());
    expect(saved.attachments.first.durationMs, 12500);
    expect(saved.attachments.last.durationMs, isNull);
    expect(saved.attachments.first.video, isTrue);
    expect(saved.attachments.first.displayRatio, 9 / 16);
    expect(saved.attachments.map((e) => e.frameRatio), [.8, 1.03, 1.03]);
  });
}
