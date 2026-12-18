import 'dart:async';

import 'local_media_client.dart';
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
  const ThreadedComments(this.post, {super.key, this.scroll});
  final ScrollController? scroll;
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
  static const limit = 100;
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
            if (store.commentTimes[widget.post.id] case final times?
                when times.length > e.key && times[e.key] > 0)
              'date': DateTime.fromMillisecondsSinceEpoch(times[e.key]),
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
          .limit(limit)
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

  Duration get motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 160);

  Color get accent {
    final colors = Theme.of(context).colorScheme;
    return colors.brightness == Brightness.dark
        ? colors.tertiary
        : colors.primary;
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
          icon: AnimatedScale(
            scale: selected ? 1.12 : 1,
            duration: motion,
            curve: Curves.easeOutCubic,
            child: BrandIcon(
              selected ? Icons.favorite : Icons.favorite_border,
              size: 19,
              color: selected
                  ? Theme.of(context).colorScheme.tertiary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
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
        padding: EdgeInsetsDirectional.only(start: reply ? 10 : 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            actor.avatar(context, local: local, size: reply ? 30 : 38),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                      if (row['date'] is DateTime) RelativeTime(row['date']),
                      if (row['edited'] == true)
                        Text(
                          AppLocalizations.of(context).commentEdited,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    row['text'] as String,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          alignment: AlignmentDirectional.centerStart,
                          foregroundColor: accent,
                          minimumSize: const Size(48, 44),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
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
                      if (local
                          ? authorUid == 'me'
                          : uid != null &&
                                (authorRestaurantId == null
                                    ? uid == authorUid
                                    : s.managedBusiness(authorRestaurantId) !=
                                          null))
                        _CommentActions(
                          key: ValueKey(id),
                          posted: row['date'] as DateTime?,
                          text: row['text'] as String,
                          change: (replacement) async {
                            if (!mounted || s.profileUserId != uid) {
                              throw StateError('Session changed');
                            }
                            if (local) {
                              final index = demoRows.indexOf(row);
                              if (index < 0) {
                                throw StateError('Comment missing');
                              }
                              if (!widget.post.demo) {
                                s.changeLocalComment(
                                  widget.post.id,
                                  index,
                                  row['text'],
                                  replacement,
                                );
                              }
                              setState(() {
                                if (replacement == null) {
                                  demoRows.removeAt(index);
                                  demoLikes.remove(id);
                                } else {
                                  row['text'] = replacement;
                                  row['edited'] = true;
                                }
                              });
                            } else {
                              await s.remotePosts!.media.socialRequest(
                                '/v1/posts/${widget.post.id}/comments/$id',
                                {'text': ?replacement},
                                method: replacement == null
                                    ? 'DELETE'
                                    : 'PATCH',
                                expectedUid: uid,
                              );
                            }
                            if (mounted &&
                                replacement == null &&
                                (parent == id || replyToId == id)) {
                              setState(clearReply);
                            }
                          },
                        )
                      else if ((s.remotePosts, uid)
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
    final l = AppLocalizations.of(context);
    if (rows.isEmpty) {
      return message(EmptyState(l.startConversation, l.completion6));
    }
    return ListView.separated(
      controller: widget.scroll,
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      separatorBuilder: (_, _) => Divider(
        height: 16,
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 8),
      itemCount: roots.length,
      itemBuilder: (_, i) => Column(
        children: [
          tile(roots[i], false),
          for (final reply in replies[roots[i]['id']] ?? const [])
            Container(
              margin: const EdgeInsetsDirectional.only(start: 20),
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 2,
                  ),
                ),
              ),
              child: tile(reply, true),
            ),
        ],
      ),
    );
  }

  Widget message(Widget body) => ListView(
    controller: widget.scroll,
    physics: const AlwaysScrollableScrollPhysics(
      parent: ClampingScrollPhysics(),
    ),
    padding: EdgeInsets.zero,
    children: [body],
  );

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final l = AppLocalizations.of(context);
    if (local) return panel(list(demoRows), demoRows.length);
    if (stream == null) return panel(message(EmptyState(l.ui19, l.ui73)), null);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (_, snapshot) {
        if (snapshot.hasError) {
          return panel(message(EmptyState(l.ui21, l.ui17)), null);
        }
        if (!snapshot.hasData) {
          return panel(
            message(
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                ),
              ),
            ),
            null,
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
                'edited': j['editedAt'] != null,
                'parent': j['parentId'],
                'date': (j['createdAt'] as Timestamp?)?.toDate(),
              };
            })
            .toList();
        return panel(
          list(rows),
          rows.length,
          capped: snapshot.data!.docs.length == limit,
        );
      },
    );
  }

  Widget panel(Widget body, int? count, {bool capped = false}) {
    final colors = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: widget.scroll == null ? keyboard : 0),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, bounds) {
            // Leave room for retry text, the reply action and the keyboard.
            final lineHeight = MediaQuery.textScalerOf(context).scale(16) * 1.5;
            final compact =
                bounds.maxHeight < 300 + lineHeight || error != null;
            final tiny =
                bounds.maxHeight < 180 + lineHeight ||
                (error != null && bounds.maxHeight < 320);
            return Column(
              children: [
                if (!tiny) ...[
                  if (widget.scroll != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        key: const ValueKey('comments-handle'),
                        height: 4,
                        width: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: colors.onSurfaceVariant.withValues(alpha: .55),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            [
                              l.comments,
                              if (count != null && count > 0)
                                '(${MaterialLocalizations.of(context).formatDecimal(count)}${capped ? '+' : ''})',
                              if (widget.post.demo) l.completion19,
                            ].join(' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('close-comments'),
                        tooltip: MaterialLocalizations.of(context)
                            .closeButtonTooltip,
                        onPressed: () => Navigator.maybePop(context),
                        icon: BrandIcon(
                          Icons.close_rounded,
                          size: 22,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Divider(height: 1, color: colors.outlineVariant),
                ],
                Expanded(child: body),
                Divider(height: 1, color: colors.outlineVariant),
                if (error != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: bounds.maxHeight * .32,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ),
                  ),
                AnimatedSize(
                  duration: motion,
                  alignment: Alignment.bottomCenter,
                  curve: Curves.easeOutCubic,
                  child: replyingTo == null || tiny
                      ? const SizedBox.shrink()
                      : ColoredBox(
                          color: colors.tertiary.withValues(alpha: .08),
                          child: Row(
                            children: [
                              const SizedBox(width: 20),
                              Expanded(
                                child: Text(
                                  l.replyingTo(replyingTo!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: AppLocalizations.of(context).ui10,
                                onPressed: sending
                                    ? null
                                    : () => setState(clearReply),
                                icon: BrandIcon(
                                  Icons.close,
                                  size: 18,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: compact ? 4 : 12,
                  ),
                  child: TextFieldTapRegion(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: input,
                            focusNode: focus,
                            readOnly: sending,
                            onTapOutside: (_) => focus.unfocus(),
                            minLines: 1,
                            maxLines: compact
                                ? 1
                                : (bounds.maxHeight < 400 ? 2 : 4),
                            maxLength: 1000,
                            buildCounter:
                                (
                                  context, {
                                  required currentLength,
                                  required isFocused,
                                  required maxLength,
                                }) {
                                  if (compact ||
                                      maxLength == null ||
                                      maxLength - currentLength > 100) {
                                    return null;
                                  }
                                  final local = MaterialLocalizations.of(
                                    context,
                                  );
                                  return Text(
                                    '${local.formatDecimal(currentLength)} / ${local.formatDecimal(maxLength)}',
                                    textDirection: TextDirection.ltr,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: currentLength == maxLength
                                              ? colors.error
                                              : colors.onSurfaceVariant,
                                        ),
                                  );
                                },
                            textInputAction: TextInputAction.newline,
                            decoration: InputDecoration(
                              suffixIcon: tiny && replyingTo != null
                                  ? IconButton(
                                      tooltip: l.ui10,
                                      onPressed: sending
                                          ? null
                                          : () => setState(clearReply),
                                      icon: Icon(
                                        Icons.close,
                                        color: accent,
                                        size: 18,
                                      ),
                                    )
                                  : null,
                              hintText: parent == null
                                  ? AppLocalizations.of(context).addComment
                                  : AppLocalizations.of(context).writeReply,
                              isDense: true,
                              filled: true,
                              fillColor: colors.surfaceContainer,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide(
                                  color: accent,
                                  width: 1.5,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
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
                                : const BrandIcon.foreground(
                                    Icons.arrow_upward,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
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
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (latest != null)
                SocialActor(
                  uid: latest['uid'] as String? ?? '',
                  name: latest['name'] as String? ?? l.profileUnavailable,
                  restaurantId: latest['authorRestaurantId'] as String?,
                  builder: (_, actor) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${actor.name}  ',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: latest['text'] as String? ?? ''),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.3),
                    ),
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

typedef _ChangeComment = Future<void> Function(String? replacement);

class _CommentActions extends StatefulWidget {
  const _CommentActions({
    super.key,
    required this.posted,
    required this.text,
    required this.change,
  });
  final DateTime? posted;
  final String text;
  final _ChangeComment change;
  @override
  State<_CommentActions> createState() => _CommentActionsState();
}

class _CommentActionsState extends State<_CommentActions> {
  Timer? _unlock;
  void schedule() {
    _unlock?.cancel();
    _unlock = null;
    final delay = widget.posted
        ?.add(const Duration(minutes: 5))
        .difference(DateTime.now());
    if (delay != null && delay > Duration.zero) {
      _unlock = Timer(delay, () => setState(() => _unlock = null));
    }
  }

  @override
  void initState() {
    super.initState();
    schedule();
  }

  @override
  void didUpdateWidget(_CommentActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.posted != oldWidget.posted) schedule();
  }

  @override
  void dispose() {
    _unlock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_unlock != null) {
      return Tooltip(
        message: l.commentWait,
        triggerMode: TooltipTriggerMode.tap,
        child: const SizedBox.square(
          dimension: 44,
          child: Icon(Icons.schedule_outlined, size: 18),
        ),
      );
    }
    return PopupMenuButton<bool>(
      tooltip: l.commentOptions,
      icon: const Icon(Icons.more_horiz, size: 20),
      itemBuilder: (_) => [
        PopupMenuItem(value: false, child: Text(l.editComment)),
        PopupMenuItem(
          value: true,
          child: Text(
            l.deleteComment,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
      onSelected: (deleting) {
        final current = widget;
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _ChangeDialog(
            original: current.text,
            deleting: deleting,
            change: current.change,
          ),
        );
      },
    );
  }
}

class _ChangeDialog extends StatefulWidget {
  const _ChangeDialog({
    required this.original,
    required this.deleting,
    required this.change,
  });
  final String original;
  final bool deleting;
  final _ChangeComment change;
  @override
  State<_ChangeDialog> createState() => _ChangeDialogState();
}

class _ChangeDialogState extends State<_ChangeDialog> {
  late final input = TextEditingController(text: widget.original);
  bool busy = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.change(widget.deleting ? null : input.text.trim());
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      setState(() {
        busy = false;
        error = e is MediaFailure && e.code == 'comment_too_recent'
            ? l.commentWait
            : l.commentChangeFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final deleting = widget.deleting;
    final valid =
        deleting ||
        (input.text.trim().isNotEmpty &&
            input.text.trim() != widget.original &&
            input.text.trim().length <= 1000);
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(deleting ? l.deleteCommentTitle : l.editComment),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (deleting)
              Text(l.deleteCommentWarning)
            else
              TextField(
                controller: input,
                autofocus: true,
                readOnly: busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                onChanged: (_) => setState(() {}),
              ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            style: deleting
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  )
                : null,
            onPressed: busy || !valid ? null : submit,
            child: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(deleting ? l.delete : l.saveChanges),
          ),
        ],
      ),
    );
  }
}
