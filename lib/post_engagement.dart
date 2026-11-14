import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';

// Short-lived, bounded aggregate cache shared by recent and top mentions.
// Counts come from Firestore, never from the currently loaded feed subset.
final _counts =
    <String, ({DateTime at, Future<({int likes, int comments})> value})>{};
Future<({int likes, int comments})> postEngagement(String id) {
  final cached = _counts[id];
  if (cached != null &&
      DateTime.now().difference(cached.at) < const Duration(minutes: 1)) {
    return cached.value;
  }
  if (_counts.length >= 200) _counts.remove(_counts.keys.first);
  final db = FirebaseFirestore.instance;
  final future =
      Future.wait([
        db
            .collection('postInteractions')
            .where('postId', isEqualTo: id)
            .where('kind', isEqualTo: 'like')
            .count()
            .get(),
        db.collection('posts').doc(id).collection('comments').count().get(),
      ]).then(
        (values) =>
            (likes: values[0].count ?? 0, comments: values[1].count ?? 0),
      );
  _counts[id] = (at: DateTime.now(), value: future);
  return future;
}

Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> rankMentions(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> rows,
) async {
  final scores = <String, int>{};
  // At most four posts in flight, including on large restaurant accounts.
  for (var start = 0; start < rows.length; start += 4) {
    await Future.wait(
      rows.skip(start).take(4).map((row) async {
        final value = await postEngagement(row.id);
        scores[row.id] = value.likes + value.comments;
      }),
    );
  }
  return [...rows]
    ..sort((a, b) => (scores[b.id] ?? 0).compareTo(scores[a.id] ?? 0));
}

class PostEngagementLine extends StatefulWidget {
  const PostEngagementLine({super.key, required this.id});
  final String id;
  @override
  State<PostEngagementLine> createState() => _PostEngagementLineState();
}

class _PostEngagementLineState extends State<PostEngagementLine> {
  late Future<({int likes, int comments})> request = postEngagement(widget.id);
  @override
  void didUpdateWidget(covariant PostEngagementLine old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) request = postEngagement(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<({int likes, int comments})>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Text(l.bizLoadError);
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 12,
            width: 40,
            child: LinearProgressIndicator(),
          );
        }
        final count = snapshot.data!;
        return Text(
          '${count.likes} ${l.bizLikes} · ${count.comments} ${l.bizComments}',
        );
      },
    );
  }
}
