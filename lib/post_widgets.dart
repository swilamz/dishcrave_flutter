import 'video_controls.dart';
import 'business.dart';
import 'menu_item_detail.dart';
import 'restaurant_profile_repository.dart';
import 'restaurant_picker.dart' show restaurantItems;

import 'brand_icons.dart';
import 'dish_plate_icon.dart';
import 'blocking_ui.dart';
import 'cloud_social.dart';
import 'remote_media_image.dart';
import 'interface_labels.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'post_management.dart';
import 'safety_report.dart';
import 'relative_time.dart';
import 'threaded_comments.dart';
import 'post_engagement.dart';
import 'social_models.dart';
import 'social_actor.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'discovery.dart';
import 'media_carousel.dart';

void openPost(
  BuildContext context,
  FoodPost post, {
  int initialMedia = 0,
  ValueChanged<FoodPost?>? onUpdated,
  ValueChanged<bool>? onSavedChanged,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => _PostDetail(
      post: post,
      initialMedia: initialMedia,
      onUpdated: onUpdated,
      onSavedChanged: onSavedChanged,
    ),
  ),
);

class _PostDetail extends StatefulWidget {
  const _PostDetail({
    required this.post,
    required this.initialMedia,
    this.onUpdated,
    this.onSavedChanged,
    this.expanded = false,
    this.videoView,
  });
  final bool expanded;
  final Widget? videoView;
  final FoodPost post;
  final int initialMedia;
  final ValueChanged<FoodPost?>? onUpdated;
  final ValueChanged<bool>? onSavedChanged;

  @override
  State<_PostDetail> createState() => _PostDetailState();
}

class _PostDetailState extends State<_PostDetail> {
  Stream<FoodPost?>? _updates;
  String? _uid;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final store = SocialScope.of(context);
    _uid = store.profileUserId;
    _updates = widget.post.demo
        ? null
        : store.remotePosts?.watchPost(widget.post.id).map((post) {
            if (mounted &&
                SocialScope.read(context).profileUserId == _uid &&
                (post == null || post.revision > widget.post.revision)) {
              widget.onUpdated?.call(post);
            }
            return post;
          });
    _initialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final store = SocialScope.of(context);
    final changedAccount = _uid != store.profileUserId;
    Widget unavailable() => Center(
      child: Text(
        l.feedPostUnavailable,
        style: widget.expanded ? const TextStyle(color: Colors.white) : null,
      ),
    );
    Widget card(FoodPost post) {
      if (!store.showsPost(post)) {
        return unavailable();
      }
      if (widget.expanded) {
        final index = widget.initialMedia;
        if (index >= post.attachments.length ||
            post.attachments[index].path !=
                widget.post.attachments[index].path) {
          return unavailable();
        }
        return ExpandedPostMedia(
          post.attachments[index],
          videoView: widget.videoView,
        );
      }
      return SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              child: PostCard(
                post,
                detail: true,
                initialMedia: widget.initialMedia,
                onSavedChanged: widget.onSavedChanged,
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: widget.expanded ? Colors.black : null,
      appBar: widget.expanded
          ? AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              leading: const CloseButton(),
            )
          : AppBar(title: Text(l.ui32)),
      body: changedAccount
          ? unavailable()
          : _updates == null
          ? card(widget.post)
          : StreamBuilder<FoodPost?>(
              stream: _updates,
              builder: (context, snapshot) {
                if (snapshot.hasError ||
                    (snapshot.connectionState == ConnectionState.active &&
                        snapshot.data == null)) {
                  return unavailable();
                }
                return card(snapshot.data ?? widget.post);
              },
            ),
    );
  }
}

class PostCard extends StatefulWidget {
  const PostCard(
    this.post, {
    super.key,
    this.detail = false,
    this.initialMedia = 0,
    this.engagementActive = true,
    this.inlineVideo = false,
    this.onSavedChanged,
  });

  final int initialMedia;
  final FoodPost post;
  final bool detail, engagementActive, inlineVideo;
  final ValueChanged<bool>? onSavedChanged;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  void _expand(FoodPost post, int index, [Widget? videoView]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _PostDetail(
          post: post,
          initialMedia: index,
          expanded: true,
          videoView: videoView,
        ),
      ),
    );
  }

  bool heart = false;
  PostEngagementController? _engagementController;
  PostEngagementEntry? _engagement;

  void _syncEngagement() {
    final store = SocialScope.of(context);
    final controller = widget.post.demo ? null : store.postEngagement;
    final uid = store.profileUserId;
    final active =
        widget.engagementActive && TickerMode.valuesOf(context).enabled;
    final current = _engagement;
    if (active &&
        controller != null &&
        identical(controller, _engagementController) &&
        current?.uid == uid &&
        current?.postId == widget.post.id) {
      return;
    }
    if (current != null) _engagementController?.release(current);
    _engagementController = controller;
    _engagement = controller != null && uid != null && active
        ? controller.acquire(widget.post.id, uid)
        : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncEngagement();
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.engagementActive != widget.engagementActive) {
      _syncEngagement();
    }
  }

  @override
  void dispose() {
    if (_engagement case final entry?) _engagementController?.release(entry);
    super.dispose();
  }

  bool _local(SocialStore store) =>
      widget.post.demo || store.remotePosts == null;

  void like(SocialStore store) {
    if (_local(store)) {
      store.toggle(store.liked, widget.post.id);
    } else {
      _engagement?.toggleLike();
    }
  }

  Future<void> _toggleSave(SocialStore store) async {
    if (_local(store)) {
      store.toggle(store.savedPosts, widget.post.id);
      widget.onSavedChanged?.call(store.savedPosts.contains(widget.post.id));
      return;
    }
    final entry = _engagement;
    await entry?.toggleSave();
    if (!mounted ||
        entry == null ||
        !identical(_engagement, entry) ||
        entry.value.pendingSave) {
      return;
    }
    if (entry.value.saved case final saved?) widget.onSavedChanged?.call(saved);
  }

  // Keep the same widget type at both ends of the caption column. Swapping
  // wrappers remounts the restaurant stream and drops its row for a frame.
  static final _inactive = Listenable.merge(const []);

  Widget _engagementBuilder(
    Widget Function(PostEngagementState?) builder, {
    bool useCache = true,
  }) {
    final entry = _engagement;
    return ListenableBuilder(
      listenable: entry ?? _inactive,
      builder: (context, _) {
        if (entry != null) return builder(entry.value);
        final uid = SocialScope.of(context).profileUserId;
        return builder(
          useCache && uid != null
              ? _engagementController?.cachedState(widget.post.id, uid)
              : null,
        );
      },
    );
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
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 6),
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
                  child: OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      InkWell(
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
                    ],
                  ),
                ),
                if (own && s.remotePosts != null) OwnerPostOptions(p),
                if ((s.remotePosts, s.profileUserId)
                    case (final remote?, final uid?) when !own && !p.demo)
                  SafetyReportMenu(
                    target: ReportTarget.post(p.id),
                    media: remote.media,
                    viewerUid: uid,
                    authorUid: p.author,
                    authorRestaurantId: p.authorRestaurantId,
                    onBlock:
                        actor.isBusiness ||
                            actor.uid.isEmpty ||
                            actor.uid == uid
                        ? null
                        : () => showBlockConfirmation(
                            context,
                            BlockedAccount(
                              actor.uid,
                              name: actor.name,
                              handle: actor.handle,
                            ),
                            viewerUid: uid,
                          ),
                  ),
              ],
            ),
          ),
        ),

        GestureDetector(
          onDoubleTap: () {
            final liked = _local(s)
                ? s.liked.contains(p.id)
                : _engagement?.value.liked;
            if (liked == false) like(s);
            setState(() => heart = true);
            Future.delayed(const Duration(milliseconds: 650), () {
              if (mounted) setState(() => heart = false);
            });
          },
          child: AspectRatio(
            aspectRatio: p.attachments.first.frameRatio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MediaCarousel(
                  items: p.attachments,
                  playVideos: widget.detail || widget.inlineVideo,
                  active: !widget.inlineVideo || widget.engagementActive,
                  inlineVideo: widget.inlineVideo,
                  initialPage: widget.initialMedia,
                  onOpenVideo: (index) => _expand(p, index),
                  openViewer: (index, view) => _expand(p, index, view),
                  onOpenPhoto: (index) => _expand(p, index),
                ),
                if (!p.video && p.attachments.length == 1)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DishPlateIcon(
                              size: 15,
                              color: Theme.of(context).colorScheme.tertiary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                categoryLabel(context, p.category),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    opacity: heart ? 1 : 0,
                    child: const Center(
                      child: BrandIcon(Icons.favorite, size: 90),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Action buttons - Save moved to the far right
        _engagementBuilder((state) {
          final liked = _local(s) ? s.liked.contains(p.id) : state?.liked;
          final saved = _local(s) ? s.savedPosts.contains(p.id) : state?.saved;
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
            child: SizedBox(
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  PostActionButton(
                    tooltip: liked == true
                        ? AppLocalizations.of(context).unlikePost
                        : AppLocalizations.of(context).likePost,
                    onPressed:
                        liked == null || (!_local(s) && _engagement == null)
                        ? null
                        : () => like(s),
                    icon: AnimatedScale(
                      scale: liked == true ? 1.12 : 1,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      child: BrandIcon(
                        liked == true ? Icons.favorite : Icons.favorite_border,
                        color: liked == true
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
                    tooltip: saved == true
                        ? AppLocalizations.of(context).unsavePost
                        : AppLocalizations.of(context).savePost,
                    onPressed:
                        saved == null || (!_local(s) && _engagement == null)
                        ? null
                        : () => _toggleSave(s),
                    icon: BrandIcon(
                      saved == true ? Icons.bookmark : Icons.bookmark_border,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _engagementBuilder((state) {
                final likes = _local(s)
                    ? p.likes + (s.liked.contains(p.id) ? 1 : 0)
                    : state?.likes;
                return Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (likes == null)
                      const SizedBox(height: 16)
                    else
                      Text(
                        AppLocalizations.of(context).likesCount(likes),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (p.createdAt != null) RelativeTime(p.createdAt!),
                    if (state?.failed == true && _engagement != null)
                      TextButton(
                        onPressed: _engagement?.retry,
                        child: Text(AppLocalizations.of(context).retry),
                      ),
                  ],
                );
              }),
              if (p.caption.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  p.caption,
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
              ],
              if (p.authorRestaurantId case final authorId?)
                _RestaurantTag(
                  id: authorId,
                  businessStory: true,
                  itemId:
                      p.restaurantId == null &&
                          (p.businessRestaurantId == null ||
                              p.businessRestaurantId == authorId)
                      ? p.businessMenuItemId
                      : null,
                )
              else if (p.businessRestaurantId != null)
                _RestaurantTag(
                  id: p.businessRestaurantId!,
                  itemId: p.businessMenuItemId,
                ),
              if (place != null && p.authorRestaurantId == null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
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
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'demo.salma: That looks incredible! Was it actually worth trying? 😭',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              if (!p.demo && s.remotePosts != null)
                _engagementBuilder(
                  (state) => CommentPreview(
                    p,
                    count: state?.comments,
                    onOpen: () => showComments(context, p),
                  ),
                  // A positive count starts a live preview query. Keep it visible-only.
                  useCache: false,
                )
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
      showDragHandle: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) {
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: LayoutBuilder(
            builder: (context, bounds) {
              // Keep the composer usable on short displays and above the IME.
              final height = bounds.maxHeight;
              if (height <= 0) return const SizedBox.shrink();
              final preferred = ((height + keyboard) * .55).clamp(340.0, 560.0);
              final initial = (preferred / height).clamp(0.0, 1.0);
              return DraggableScrollableSheet(
                expand: false,
                initialChildSize: initial,
                minChildSize: initial * .62,
                snap: true,
                snapAnimationDuration: MediaQuery.disableAnimationsOf(context)
                    ? const Duration(milliseconds: 1)
                    : const Duration(milliseconds: 180),
                snapSizes: [initial],
                builder: (_, scroll) => ThreadedComments(post, scroll: scroll),
              );
            },
          ),
        );
      },
    );

class CommentsSheet extends ThreadedComments {
  const CommentsSheet(super.post, {super.key});
}

class PhotoGrid extends StatelessWidget {
  const PhotoGrid(
    this.posts, {
    super.key,
    this.onPostChanged,
    this.onSavedChanged,
  });
  final List<FoodPost> posts;
  final void Function(String, FoodPost?)? onPostChanged;
  final void Function(String, bool)? onSavedChanged;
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
            onTap: () => openPost(
              context,
              post,
              onUpdated: (updated) => onPostChanged?.call(post.id, updated),
              onSavedChanged: (saved) => onSavedChanged?.call(post.id, saved),
            ),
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
                          FoodImage(post.media, decodeSize: 480)
                        else if (post.media.startsWith('local-media:'))
                          RemoteMediaImage(
                            post.media.substring(12),
                            thumbnail: true,
                            decodeWidth: 480,
                          )
                        else
                          ColoredBox(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                          ),
                        if (post.video &&
                            (post.attachments.first.durationMs ?? 0) > 0)
                          PositionedDirectional(
                            end: 8,
                            bottom: 8,
                            child: VideoDurationBadge(
                              post.attachments.first.durationMs!,
                            ),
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
  const _RestaurantTag({
    required this.id,
    this.itemId,
    this.businessStory = false,
  });
  final String id;
  final String? itemId;
  final bool businessStory;
  @override
  State<_RestaurantTag> createState() => _RestaurantTagState();
}

class _RestaurantTagState extends State<_RestaurantTag> {
  late Stream<RestaurantProfileData?> restaurant = load();
  Stream<RestaurantProfileData?> load() => FirestoreRestaurantProfileRepository(
    db: SocialScope.read(context).remotePosts?.db,
  ).restaurant(widget.id);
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
      final product = restaurantItems(data)
          .where((item) => item.id == widget.itemId)
          .firstOrNull;
      final hasItem = product != null && product.name.trim().isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.businessStory && data.storyLocation.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                data.storyLocation,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (!widget.businessStory || hasItem)
            PostTags(
              restaurant: data.postTagName,
              dish: hasItem ? product.name.trim() : null,
              onRestaurant: () => open(context, null),
              onDish: hasItem ? () => open(context, product.id) : null,
            ),
        ],
      );
    },
  );

  void open(BuildContext context, String? itemId) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => itemId == null
          ? RestaurantBusinessProfile(id: widget.id)
          : MenuItemDetail(restaurantId: widget.id, itemId: itemId),
    ),
  );
}

/// Give each destination its own tap target. Long names wrap to a second
/// line or move to a separate row rather than sharing a fixed 50/50 split.
class PostTags extends StatelessWidget {
  const PostTags({
    super.key,
    required this.restaurant,
    required this.onRestaurant,
    this.dish,
    this.onDish,
  });
  final String restaurant;
  final String? dish;
  final VoidCallback onRestaurant;
  final VoidCallback? onDish;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dark = c.brightness == Brightness.dark;
    Widget tag(String name, VoidCallback action, {bool food = false}) {
      final color = food
          ? (dark ? c.tertiary : const Color(0xFF963C1B))
          : (dark ? Color.lerp(c.primary, c.onPrimary, .68)! : c.primary);
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: action,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: dark ? .13 : .08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (food)
                    DishPlateIcon(size: 17, color: color)
                  else
                    BrandIcon(
                      Icons.storefront_outlined,
                      size: 17,
                      color: color,
                    ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        tag(restaurant, onRestaurant),
        if (dish != null && onDish != null) tag(dish!, onDish!, food: true),
      ],
    );
  }
}
