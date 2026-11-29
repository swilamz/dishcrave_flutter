import 'brand_icons.dart';
import 'blocking_ui.dart';
import 'cloud_social.dart';
import 'l10n/app_localizations.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'social_actor.dart';
import 'safety_report.dart';
import 'widgets.dart';
import 'relative_time.dart';
import 'social_models.dart';
import 'social_store.dart';

class ThreadedComments extends StatefulWidget {
  const ThreadedComments(this.post, {super.key});
  final FoodPost post;
  @override
  State<ThreadedComments> createState() => _ThreadedCommentsState();
}

class _ThreadedCommentsState extends State<ThreadedComments> {
  final input = TextEditingController(), focus = FocusNode();
  String? parent, replyingTo, error, pendingId;
  String? replyToId, replyingUid, pendingReplyToId;
  bool sending = false;
  String? pendingText, pendingParent, pendingRestaurant;
  final likeStreams = <String, Stream<QuerySnapshot<Map<String, dynamic>>>>{};
  int limit = 100;
  bool localLoaded = false;
  bool get local =>
      widget.post.demo || SocialScope.of(context).remotePosts == null;
  late final demoRows = <Map<String, dynamic>>[
    if (widget.post.demo)
      {
        'id': 'demo-comment',
        'uid': 'demo-salma',
        'name': 'demo.salma',
        'text': 'That looks incredible! Was it actually worth trying? 😭',
        'parent': null,
        'date': DateTime.now().subtract(const Duration(hours: 2)),
      },
  ];
  final demoLikes = <String>{};
  Stream<QuerySnapshot<Map<String, dynamic>>>? stream;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    if (store.isBlocked(replyingUid)) clearReply();
    final remote = store.remotePosts;
    if (remote == null && !widget.post.demo && !localLoaded) {
      localLoaded = true;
      final old = store.comments[widget.post.id] ?? [];
      demoRows.addAll(
        old.asMap().entries.map(
          (e) => <String, dynamic>{
            'id': 'local-${e.key}',
            'uid': 'me',
            'name': store.handle,
            'text': e.value,
            'parent': null,
          },
        ),
      );
    }
    if (!widget.post.demo && remote != null) {
      stream ??= remote.db
          .collection('posts')
          .doc(widget.post.id)
          .collection('comments')
          .orderBy('createdAt')
          .limit(100)
          .snapshots();
    }
  }

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void clearReply() {
    parent = replyingTo = replyToId = replyingUid = pendingId = null;
  }

  Future<void> send() async {
    final text = input.text.trim(), replyParent = parent, recipient = replyToId;
    if (text.isEmpty || sending) return;
    final s = SocialScope.of(context);
    setState(() {
      sending = true;
      error = null;
    });
    try {
      if (local) {
        if (!widget.post.demo) s.comment(widget.post, text);
        demoRows.add({
          'id': 'demo-${DateTime.now().microsecondsSinceEpoch}',
          'uid': 'me',
          'name': widget.post.demo ? 'You (demo)' : s.handle,
          'text': text,
          'parent': replyParent,
          'date': DateTime.now(),
        });
      } else {
        final db = s.remotePosts?.db, uid = s.profileUserId;
        final restaurant = s.activeBusiness;
        if (db == null || uid == null) {
          throw StateError('Sign in to send a comment.');
        }
        if (s.isBusinessContext && restaurant == null) {
          throw StateError('Select an approved business before commenting.');
        }
        final collection = db
            .collection('posts')
            .doc(widget.post.id)
            .collection('comments');
        if (pendingText != text ||
            pendingParent != replyParent ||
            pendingReplyToId != recipient ||
            pendingRestaurant != restaurant?.id) {
          pendingId = null;
        }
        pendingText = text;
        pendingParent = replyParent;
        pendingReplyToId = recipient;
        pendingRestaurant = restaurant?.id;
        pendingId ??= collection.doc().id;
        await s.remotePosts!.media.socialRequest(
          '/v1/posts/${widget.post.id}/comments/$pendingId',
          {
            'text': text,
            'parentId': replyParent,
            'replyToId': ?recipient,
            if (restaurant != null) 'authorRestaurantId': restaurant.id,
          },
          method: 'PUT',
          expectedUid: uid,
        );
      }
      if (!mounted) return;
      input.clear();
      setState(clearReply);
      focus.requestFocus();
    } catch (_) {
      if (mounted) {
        setState(() => error = AppLocalizations.of(context).sendFailure);
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Widget tile(Map<String, dynamic> row, bool reply) {
    final id = row['id'] as String;
    final s = SocialScope.of(context);
    final db = s.remotePosts?.db, uid = s.profileUserId;
    final authorUid = row['uid'] as String? ?? '';
    final authorRestaurantId = row['authorRestaurantId'] as String?;
    Widget heart(int count, bool selected, VoidCallback? action) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: selected
              ? AppLocalizations.of(context).unlikeComment
              : AppLocalizations.of(context).likeComment,
          onPressed: action,
          icon: BrandIcon(
            selected ? Icons.favorite : Icons.favorite_border,
            size: 19,
            color: selected
                ? Theme.of(context).colorScheme.tertiary
                : Theme.of(context).colorScheme.primary,
          ),
        ),
        if (count > 0) Text('$count', style: const TextStyle(fontSize: 11)),
      ],
    );
    return SocialActor(
      uid: authorUid,
      name:
          row['name'] as String? ??
          AppLocalizations.of(context).profileUnavailable,
      restaurantId: authorRestaurantId,
      builder: (context, actor) => Padding(
        padding: EdgeInsetsDirectional.only(start: reply ? 34 : 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            actor.avatar(context, local: local, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => actor.open(context),
                    child: Text(
                      actor.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(row['text'] as String),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      if (row['date'] is DateTime) RelativeTime(row['date']),
                      TextButton(
                        onPressed: sending || (!reply && row['parent'] != null)
                            ? null
                            : () {
                                setState(() {
                                  parent = reply ? row['parent'] : id;
                                  replyingTo = actor.name;
                                  replyingUid = actor.isBusiness
                                      ? null
                                      : actor.uid;
                                  replyToId = reply ? id : null;
                                  pendingId = null;
                                });
                                focus.requestFocus();
                              },
                        child: Text(AppLocalizations.of(context).reply),
                      ),
                      if ((s.remotePosts, uid)
                          case (final remote?, final viewer?) when !local)
                        SafetyReportMenu(
                          target: ReportTarget.comment(id, widget.post.id),
                          media: remote.media,
                          viewerUid: viewer,
                          authorUid: authorUid,
                          authorRestaurantId: authorRestaurantId,
                          onBlock:
                              actor.isBusiness ||
                                  actor.uid.isEmpty ||
                                  actor.uid == viewer
                              ? null
                              : () => showBlockConfirmation(
                                  context,
                                  BlockedAccount(
                                    actor.uid,
                                    name: actor.name,
                                    handle: actor.handle,
                                  ),
                                  viewerUid: viewer,
                                ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (local)
              heart(
                demoLikes.contains(id) ? 1 : 0,
                demoLikes.contains(id),
                () => setState(
                  () => demoLikes.contains(id)
                      ? demoLikes.remove(id)
                      : demoLikes.add(id),
                ),
              )
            else if (db != null)
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: likeStreams.putIfAbsent(
                  id,
                  () => db
                      .collection('posts')
                      .doc(widget.post.id)
                      .collection('comments')
                      .doc(id)
                      .collection('likes')
                      .snapshots(),
                ),
                builder: (context, snapshot) {
                  final likes = snapshot.data?.docs ?? [];
                  final selected = likes.any((d) => d.id == uid);
                  return heart(
                    likes.length,
                    selected,
                    uid == null
                        ? null
                        : () async {
                            try {
                              final ref = db
                                  .collection('posts')
                                  .doc(widget.post.id)
                                  .collection('comments')
                                  .doc(id)
                                  .collection('likes')
                                  .doc(uid);
                              if (selected) {
                                await ref.delete();
                              } else {
                                await ref.set({
                                  'createdAt': FieldValue.serverTimestamp(),
                                });
                              }
                            } catch (_) {
                              if (mounted) {
                                setState(
                                  () => error =
                                      'Could not save this like. Try again.',
                                );
                              }
                            }
                          },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget list(List<Map<String, dynamic>> rows) {
    final ids = {for (final row in rows) row['id']};
    final roots = <Map<String, dynamic>>[];
    final replies = <Object, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final parentId = row['parent'];
      if (parentId != null && ids.contains(parentId)) {
        replies.putIfAbsent(parentId, () => []).add(row);
      } else {
        roots.add(row);
      }
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: roots.length,
      itemBuilder: (_, i) => Column(
        children: [
          tile(roots[i], false),
          for (final reply in replies[roots[i]['id']] ?? const [])
            tile(reply, true),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final store = SocialScope.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 600,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context).comments,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.post.demo)
                      Text(
                        AppLocalizations.of(context).completion19,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: local
                    ? list(demoRows)
                    : stream == null
                    ? EmptyState(
                        AppLocalizations.of(context).ui19,
                        AppLocalizations.of(context).ui73,
                      )
                    : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: stream,
                        builder: (_, snapshot) {
                          if (snapshot.hasError) {
                            return EmptyState(
                              AppLocalizations.of(context).ui21,
                              AppLocalizations.of(context).ui17,
                            );
                          }
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          final rows = snapshot.data!.docs
                              .where((doc) {
                                final data = doc.data();
                                return store.showsActor(
                                  data['uid'] as String?,
                                  data['authorRestaurantId'] as String?,
                                );
                              })
                              .map((d) {
                                final j = d.data();
                                return <String, dynamic>{
                                  'id': d.id,
                                  'uid': j['uid'],
                                  'name': j['name'],
                                  'authorRestaurantId': j['authorRestaurantId'],
                                  'text': j['text'],
                                  'parent': j['parentId'],
                                  'date': (j['createdAt'] as Timestamp?)
                                      ?.toDate(),
                                };
                              })
                              .toList();
                          return rows.isEmpty
                              ? EmptyState(
                                  AppLocalizations.of(context)
                                      .startConversation,
                                  AppLocalizations.of(context).completion6,
                                )
                              : list(rows);
                        },
                      ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                  ),
                ),
              if (replyingTo != null)
                Row(
                  children: [
                    const SizedBox(width: 20),
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context).replyingTo(replyingTo!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context).ui10,
                      onPressed: sending ? null : () => setState(clearReply),
                      icon: const BrandIcon(Icons.close, size: 18),
                    ),
                  ],
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
                child: TextFieldTapRegion(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          focusNode: focus,
                          readOnly: sending,
                          onTapOutside: (_) => focus.unfocus(),
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 1000,
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            hintText: parent == null
                                ? AppLocalizations.of(context).addComment
                                : AppLocalizations.of(context).writeReply,
                            counterText: '',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: input,
                        builder: (context, value, _) => IconButton.filled(
                          key: const ValueKey('send-comment'),
                          tooltip: AppLocalizations.of(context).sendComment,
                          onPressed: sending || value.text.trim().isEmpty
                              ? null
                              : send,
                          style: IconButton.styleFrom(
                            fixedSize: const Size(48, 48),
                            padding: const EdgeInsets.all(12),
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onPrimary,
                            disabledBackgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            disabledForegroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: .38),
                          ),
                          icon: sending
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                  ),
                                )
                              : const BrandIcon.foreground(Icons.arrow_upward),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Count comes from the scoped engagement entry. Only posts with comments
/// open the single-document live preview query.
class CommentPreview extends StatefulWidget {
  const CommentPreview(
    this.post, {
    super.key,
    required this.count,
    required this.onOpen,
  });
  final FoodPost post;
  final int? count;
  final VoidCallback onOpen;
  @override
  State<CommentPreview> createState() => _CommentPreviewState();
}

class _CommentPreviewState extends State<CommentPreview> {
  Stream<QuerySnapshot<Map<String, dynamic>>>? _stream;
  FirebaseFirestore? _db;
  String? _postId, _uid;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _connect();
  }

  @override
  void didUpdateWidget(covariant CommentPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _connect();
  }

  void _connect() {
    final store = SocialScope.of(context);
    final db = store.remotePosts?.db;
    final uid = store.profileUserId;
    final postId = widget.post.id;
    if (db == null || uid == null || (widget.count ?? 0) == 0) {
      _stream = null;
      return;
    }
    if (_stream != null && _db == db && _uid == uid && _postId == postId) {
      return;
    }
    _db = db;
    _uid = uid;
    _postId = postId;
    _stream = db
        .collection('posts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: true)
        .limit(1)
        .snapshots();
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    key: ValueKey((_uid, _postId)),
    stream: _stream,
    builder: (context, snapshot) {
      final l = AppLocalizations.of(context);
      final store = SocialScope.of(context);
      final count = widget.count;
      final rows = snapshot.data?.docs;
      final candidate = _stream != null && rows?.isNotEmpty == true
          ? rows!.first.data()
          : null;
      final latest =
          candidate != null &&
              store.showsActor(
                candidate['uid'] as String?,
                candidate['authorRestaurantId'] as String?,
              )
          ? candidate
          : null;
      return InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (latest != null)
                SocialActor(
                  uid: latest['uid'] as String? ?? '',
                  name: latest['name'] as String? ?? l.profileUnavailable,
                  restaurantId: latest['authorRestaurantId'] as String?,
                  builder: (_, actor) => Text(
                    '${actor.name}: ${latest['text']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              Text(
                count != null && count > 0
                    ? '${l.viewComments} · ${MaterialLocalizations.of(context).formatDecimal(count)}'
                    : l.conversation,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
