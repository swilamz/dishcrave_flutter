import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'data.dart';
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'discovery.dart';
import 'profile.dart';
import 'media_carousel.dart';

void openPost(BuildContext context, FoodPost post, {int initialMedia = 0}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Food story')),
          body: SingleChildScrollView(
            child: PostCard(post, detail: true, initialMedia: initialMedia),
          ),
        ),
      ),
    );

class PostCard extends StatefulWidget {
  const PostCard(
    this.post, {
    super.key,
    this.detail = false,
    this.initialMedia = 0,
  });

  final int initialMedia;
  final FoodPost post;
  final bool detail;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool heart = false;

  void like(SocialStore store) {
    store.toggle(store.liked, widget.post.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context), p = widget.post;
    final creator = creators.where((c) => c.id == p.author).firstOrNull;
    final own = p.author == 'me';
    final name = own ? s.name : creator?.name ?? 'Food lover';
    final place = placeFor(p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 14, 12),
          child: Row(
            children: [
              Avatar(
                name,
                photo: own ? s.avatar : '',
                onTap: own ? null : () => openCreator(context, creator!),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: own ? null : () => openCreator(context, creator!),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        own ? 'Your food story' : creator!.handle,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              if (!own)
                TextButton(
                  onPressed: () => s.toggle(s.following, p.author),
                  child: Text(
                    s.following.contains(p.author) ? 'Following' : 'Follow',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              if (own)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(
                    Icons.check_circle_outline,
                    color: teal,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),

        GestureDetector(
          onDoubleTap: () {
            if (!s.liked.contains(p.id)) like(s);
            setState(() => heart = true);
            Future.delayed(const Duration(milliseconds: 650), () {
              if (mounted) setState(() => heart = false);
            });
          },
          child: AspectRatio(
            aspectRatio: 1.03,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MediaCarousel(
                  items: p.attachments,
                  playVideos: widget.detail,
                  initialPage: widget.initialMedia,
                  onOpenVideo: (index) =>
                      openPost(context, p, initialMedia: index),
                ),
                if (!p.video && p.attachments.length == 1)
                  Positioned(
                    left: 18,
                    bottom: 18,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: cream.withValues(alpha: .94),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        p.category,
                        style: const TextStyle(
                          color: teal,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: heart ? 1 : 0,
                    child: const Center(
                      child: Icon(Icons.favorite, color: cream, size: 90),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Action buttons - Save moved to the far right
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
          child: SizedBox(
            width: double.infinity,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                IconButton(
                  tooltip: s.liked.contains(p.id) ? 'Unlike post' : 'Like post',
                  onPressed: () => like(s),
                  icon: AnimatedScale(
                    scale: s.liked.contains(p.id) ? 1.12 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      s.liked.contains(p.id)
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: s.liked.contains(p.id) ? rust : ink,
                    ),
                  ),
                ),

                IconButton(
                  tooltip: 'Comment on post',
                  onPressed: () => showComments(context, p),
                  icon: const Icon(Icons.chat_bubble_outline, size: 23),
                ),

                IconButton(
                  tooltip: 'Share post',
                  onPressed: () async {
                    try {
                      final box = context.findRenderObject() as RenderBox?;

                      await SharePlus.instance.share(
                        ShareParams(
                          text:
                              '${p.caption}\n${place?.name ?? p.location}\nDiscovered on Dishcrave',
                          sharePositionOrigin: box == null
                              ? null
                              : box.localToGlobal(Offset.zero) & box.size,
                        ),
                      );
                    } catch (_) {
                      if (context.mounted) {
                        notice(
                          context,
                          'Sharing is unavailable. Please try again.',
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.ios_share, size: 23),
                ),

                const Spacer(),
                // SAVE BUTTON - FAR RIGHT
                IconButton(
                  tooltip: s.savedPosts.contains(p.id)
                      ? 'Unsave post'
                      : 'Save post',
                  onPressed: () => s.toggle(s.savedPosts, p.id),
                  icon: Icon(
                    s.savedPosts.contains(p.id)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                    color: teal,
                  ),
                ),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${p.likes + (s.liked.contains(p.id) ? 1 : 0)} likes',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                p.caption,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
              if (place != null)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: InkWell(
                    onTap: () => openRestaurant(context, place),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: teal,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          place.name,
                          style: const TextStyle(
                            color: teal,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 15, color: teal),
                      ],
                    ),
                  ),
                ),
              if (p.location.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    p.location,
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () => showComments(context, p),
                child: Text(
                  (s.comments[p.id]?.isEmpty ?? true)
                      ? 'Start the conversation'
                      : 'View ${s.comments[p.id]!.length} comments',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

void showComments(BuildContext context, FoodPost post) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (_) => CommentsSheet(post),
    );

class CommentsSheet extends StatefulWidget {
  const CommentsSheet(this.post, {super.key});

  final FoodPost post;

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final input = TextEditingController();

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = SocialScope.of(context);
    final items = s.comments[widget.post.id] ?? [];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .55,
        child: Column(
          children: [
            const Text(
              'Around the table',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      'Be the first to say something',
                      'Ask about the dish or share a recommendation.',
                      icon: Icons.chat_bubble_outline,
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) => ListTile(
                        leading: Avatar(s.name, photo: s.avatar),
                        title: Text(
                          s.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(items[i]),
                      ),
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          hintText: 'Add a comment…',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Send comment',
                      onPressed: () {
                        s.comment(widget.post, input.text);
                        input.clear();
                      },
                      icon: const Icon(Icons.arrow_upward, color: teal),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PhotoGrid extends StatelessWidget {
  const PhotoGrid(this.posts, {super.key});

  final List<FoodPost> posts;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) {
      return const EmptyState(
        'Nothing here yet',
        'Try another search, or share a food discovery of your own.',
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(
          2,
          (col) => Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: col == 1 ? 5 : 0,
                right: col == 0 ? 5 : 0,
              ),
              child: Column(
                children: [
                  for (var i = col; i < posts.length; i += 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => openPost(context, posts[i]),
                        borderRadius: BorderRadius.circular(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: AspectRatio(
                                aspectRatio: i % 3 == 0 ? .76 : 1.04,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    posts[i].video
                                        ? const ColoredBox(
                                            color: teal,
                                            child: Center(
                                              child: Icon(
                                                Icons.play_circle_outline,
                                                color: cream,
                                                size: 40,
                                              ),
                                            ),
                                          )
                                        : FoodImage(posts[i].media),
                                    if (posts[i].attachments.length > 1)
                                      Positioned(
                                        top: 9,
                                        right: 9,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: ink.withValues(alpha: .7),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.collections_outlined,
                                                color: cream,
                                                size: 13,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${posts[i].attachments.length}',
                                                style: const TextStyle(
                                                  color: cream,
                                                  fontSize: 11,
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
                            Padding(
                              padding: const EdgeInsets.fromLTRB(5, 7, 4, 2),
                              child: Text(
                                placeFor(posts[i])?.name ?? posts[i].category,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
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
        ),
      ),
    );
  }
}
