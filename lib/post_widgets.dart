import 'business.dart';
import 'menu_item_detail.dart';
import 'restaurant_picker.dart';
import 'restaurant_profile_repository.dart';

import 'brand_icons.dart';
import 'remote_media_image.dart';
import 'interface_labels.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'post_management.dart';
import 'relative_time.dart';
import 'threaded_comments.dart';
import 'social_models.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'discovery.dart';
import 'media_carousel.dart';

void openPost(BuildContext context, FoodPost post, {int initialMedia = 0}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(AppLocalizations.of(context).ui32)),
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
    final own = p.authorRestaurantId == null
        ? p.author == 'me' || p.author == s.profileUserId
        : s.activeBusiness?.id == p.authorRestaurantId;
    final name = own
        ? s.name
        : creator?.name ?? (p.authorName.isEmpty ? 'Food lover' : p.authorName);
    final place = placeFor(p);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: SocialActor(
            uid: p.author,
            name: name,
            handle: creator?.handle ?? p.authorHandle,
            restaurantId: p.authorRestaurantId,
            builder: (context, actor) => Row(
              children: [
                actor.avatar(
                  context,
                  local: p.demo || s.remotePosts == null,
                  photo: own
                      ? s.avatar
                      : p.demo
                      ? 'assets/food/coffee.jpg'
                      : '',
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () => actor.open(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          actor.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        if (p.demo)
                          Text(
                            AppLocalizations.of(context).completion23,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        if (own || actor.handle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            own
                                ? AppLocalizations.of(context).yourStory
                                : actor.handle,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (!own && (!actor.isBusiness || actor.business != null))
                  TextButton(
                    onPressed: actor.isBusiness
                        ? () => s.followCloud(
                            actor.restaurantId!,
                            restaurant: true,
                          )
                        : () => s.toggle(s.following, actor.uid),
                    child: Text(
                      (actor.isBusiness
                              ? s.followedRestaurants.contains(
                                  actor.restaurantId,
                                )
                              : s.following.contains(actor.uid))
                          ? AppLocalizations.of(context).following
                          : AppLocalizations.of(context).follow,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                if (own && s.remotePosts != null) OwnerPostOptions(p),
              ],
            ),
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
                        color: Theme.of(context).colorScheme.surface
                            .withValues(alpha: .94),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        p.category,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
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
                    child: Center(
                      child: BrandIcon(
                        Icons.favorite,
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 90,
                      ),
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
                PostActionButton(
                  tooltip: s.liked.contains(p.id)
                      ? AppLocalizations.of(context).unlikePost
                      : AppLocalizations.of(context).likePost,
                  onPressed: () => like(s),
                  icon: AnimatedScale(
                    scale: s.liked.contains(p.id) ? 1.12 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: BrandIcon(
                      s.liked.contains(p.id)
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: s.liked.contains(p.id)
                          ? Theme.of(context).colorScheme.tertiary
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),

                PostActionButton(
                  tooltip: AppLocalizations.of(context).ui18,
                  onPressed: () => showComments(context, p),
                  icon: const BrandIcon(Icons.chat_bubble_outline, size: 23),
                ),

                PostActionButton(
                  tooltip: AppLocalizations.of(context).sharePost,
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
                          AppLocalizations.of(context).completion38,
                        );
                      }
                    }
                  },
                  icon: const BrandIcon(Icons.share_outlined, size: 23),
                ),

                const Spacer(),
                // SAVE BUTTON - FAR RIGHT
                PostActionButton(
                  tooltip: s.savedPosts.contains(p.id)
                      ? AppLocalizations.of(context).unsavePost
                      : AppLocalizations.of(context).savePost,
                  onPressed: () => s.toggle(s.savedPosts, p.id),
                  icon: BrandIcon(
                    s.savedPosts.contains(p.id)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context).likesCount(
                  s.remotePosts != null
                      ? (s.onlineLikeCounts[p.id] ?? 0)
                      : p.likes + (s.liked.contains(p.id) ? 1 : 0),
                ),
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
              if (p.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: RelativeTime(p.createdAt!),
                ),
              if (p.businessRestaurantId != null)
                _RestaurantTag(
                  id: p.businessRestaurantId!,
                  itemId: p.businessMenuItemId,
                ),
              if (place != null)
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: InkWell(
                    onTap: () => openRestaurant(context, place),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandIcon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          place.name,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        BrandIcon(
                          Icons.chevron_right,
                          size: 15,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              if (p.location.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    p.location,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (p.demo)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'demo.salma: That looks incredible! Was it actually worth trying? 😭',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              if (!p.demo && s.remotePosts != null)
                CommentPreview(p, onOpen: () => showComments(context, p))
              else
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    alignment: AlignmentDirectional.centerStart,
                  ),
                  onPressed: () => showComments(context, p),
                  child: Text(
                    p.demo
                        ? 'View demo conversation'
                        : s.remotePosts != null
                        ? AppLocalizations.of(context).viewComments
                        : (s.comments[p.id]?.isEmpty ?? true)
                        ? AppLocalizations.of(context).startConversation
                        : 'View ${s.comments[p.id]!.length} comments',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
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
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => ThreadedComments(post),
    );

class CommentsSheet extends ThreadedComments {
  const CommentsSheet(super.post, {super.key});
}

class PhotoGrid extends StatelessWidget {
  const PhotoGrid(this.posts, {super.key});
  final List<FoodPost> posts;
  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    if (posts.isEmpty) {
      return EmptyState(
        AppLocalizations.of(context).ui49,
        AppLocalizations.of(context).ui88,
      );
    }
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: posts.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: .84,
        ),
        itemBuilder: (context, i) {
          final post = posts[i];
          return InkWell(
            key: ValueKey('grid-${post.id}'),
            onTap: () => openPost(context, post),
            borderRadius: BorderRadius.circular(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!post.video)
                          FoodImage(post.media)
                        else if (post.media.startsWith('local-media:'))
                          RemoteMediaImage(
                            post.media.substring(12),
                            thumbnail: true,
                          )
                        else
                          ColoredBox(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                          ),
                        if (post.video)
                          const Center(
                            child: BrandIcon(
                              Icons.play_circle_outline,
                              size: 36,
                            ),
                          ),
                        if (post.attachments.length > 1)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${post.attachments.length}',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Directionality(
                  textDirection: direction,
                  child: Text(
                    placeFor(post)?.name ??
                        categoryLabel(context, post.category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PostActionButton extends StatelessWidget {
  const PostActionButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 48,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      alignment: Alignment.center,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      iconSize: 24,
      icon: icon,
    ),
  );
}

class _RestaurantTag extends StatefulWidget {
  const _RestaurantTag({required this.id, this.itemId});
  final String id;
  final String? itemId;
  @override
  State<_RestaurantTag> createState() => _RestaurantTagState();
}

class _RestaurantTagState extends State<_RestaurantTag> {
  late Stream<RestaurantProfileData?> restaurant = load();
  Stream<RestaurantProfileData?> load() =>
      FirestoreRestaurantProfileRepository().restaurant(widget.id);
  @override
  void didUpdateWidget(covariant _RestaurantTag old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) restaurant = load();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<RestaurantProfileData?>(
    key: ValueKey(widget.id),
    stream: restaurant,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null || !data.discoverable) return const SizedBox.shrink();
      final item = restaurantItems(data)
          .where((i) => i.id == widget.itemId)
          .firstOrNull;
      return TextButton.icon(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => widget.itemId == null
                ? RestaurantBusinessProfile(id: widget.id)
                : MenuItemDetail(
                    restaurantId: widget.id,
                    itemId: widget.itemId!,
                  ),
          ),
        ),
        icon: const BrandIcon(Icons.storefront_outlined, size: 16),
        label: Text(
          item == null ? data.name : '${data.name} · ${item.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    },
  );
}
