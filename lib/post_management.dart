import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'social_models.dart';
import 'local_media_client.dart';
import 'widgets.dart';
import 'media_carousel.dart';
import 'business_story_details.dart';
import 'restaurant_picker.dart';
import 'social_store.dart';

final confirmedPublications = <String, DateTime>{};
final publicationSignals = ValueNotifier<int>(0);

class OwnerPostOptions extends StatefulWidget {
  const OwnerPostOptions(this.post, {super.key});
  final FoodPost post;
  @override
  State<OwnerPostOptions> createState() => _OwnerPostOptionsState();
}

class _OwnerPostOptionsState extends State<OwnerPostOptions> {
  Timer? timer;
  bool get confirming {
    final time = confirmedPublications[widget.post.id];
    return time != null &&
        DateTime.now().difference(time) < const Duration(seconds: 30);
  }

  void armConfirmation() {
    timer?.cancel();
    final time = confirmedPublications[widget.post.id];
    if (time != null) {
      final remaining =
          const Duration(seconds: 30) - DateTime.now().difference(time);
      if (!remaining.isNegative) {
        timer = Timer(remaining, () {
          confirmedPublications.remove(widget.post.id);
          if (mounted) setState(() {});
        });
      }
    }
  }

  void publicationChanged() {
    armConfirmation();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    publicationSignals.addListener(publicationChanged);
    armConfirmation();
  }

  @override
  void dispose() {
    publicationSignals.removeListener(publicationChanged);
    timer?.cancel();
    super.dispose();
  }

  Future<void> options() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (c) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.post.createdAt != null &&
                DateTime.now().difference(widget.post.createdAt!) <
                    const Duration(minutes: 10))
              ListTile(
                leading: const BrandIcon(Icons.edit_outlined),
                title: Text(AppLocalizations.of(context).editPost),
                subtitle: Text(AppLocalizations.of(context).editWindow),
                onTap: () => Navigator.pop(c, 'edit'),
              ),
            ListTile(
              leading: const BrandIcon(Icons.delete_outline, color: Colors.red),
              title: Text(
                AppLocalizations.of(context).deletePost,
                style: TextStyle(color: Colors.red),
              ),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
            ListTile(
              title: Text(AppLocalizations.of(context).cancel),
              onTap: () => Navigator.pop(c),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => EditPostScreen(widget.post)),
      );
    }
    if (action == 'delete' && mounted) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(AppLocalizations.of(context).deleteTitle),
          content: Text(AppLocalizations.of(context).deleteWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(AppLocalizations.of(context).delete),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await LocalMediaClient.shared.deletePost(widget.post.id);
        if (mounted) notice(context, AppLocalizations.of(context).deleted);
      } catch (e) {
        if (mounted) {
          notice(context, AppLocalizations.of(context).deleteFailure);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 48,
    height: 48,
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: confirming
          ? BrandIcon(
              Icons.check_circle_outline,
              key: ValueKey('confirmed'),
              color: Theme.of(context).colorScheme.primary,
            )
          : IconButton(
              key: const ValueKey('options'),
              tooltip: AppLocalizations.of(context).postOptions,
              onPressed: options,
              icon: const BrandIcon(Icons.more_horiz),
            ),
    ),
  );
}

class EditPostScreen extends StatefulWidget {
  const EditPostScreen(this.post, {super.key});
  final FoodPost post;
  @override
  State<EditPostScreen> createState() => _EditPostScreenState();
}

class _EditPostScreenState extends State<EditPostScreen> {
  late final caption = TextEditingController(text: widget.post.caption),
      location = TextEditingController(text: widget.post.location);
  late String category = widget.post.category;
  String? get authorId => widget.post.authorRestaurantId;
  bool get hasLegacyTag =>
      authorId != null &&
      (widget.post.restaurantId != null ||
          (widget.post.businessRestaurantId != null &&
              widget.post.businessRestaurantId != authorId));
  late String? productId = hasLegacyTag ? null : widget.post.businessMenuItemId;
  late final uid = SocialScope.read(context).profileUserId;
  late final session = SocialScope.read(context).accountSessionVersion;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    caption.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || caption.text.trim().isEmpty) return;
    final store = SocialScope.read(context);
    final l = AppLocalizations.of(context);
    void checkSession() {
      if (!canEdit(store)) throw MediaFailure(l.storyBusinessUnavailable);
      final restaurant = store.managedBusiness(authorId);
      if (restaurant != null &&
          productId != null &&
          !restaurantItems(restaurant).any((item) => item.id == productId)) {
        throw MediaFailure(
          l.itemUnavailable,
          code: 'story_menu_item_unavailable',
        );
      }
    }

    setState(() {
      busy = true;
      error = null;
    });
    try {
      checkSession();
      final media = store.remotePosts?.media ?? LocalMediaClient.shared;
      await media.socialRequest(
        '/v1/posts/${widget.post.id}',
        {
          'expectedRevision': widget.post.revision,
          'caption': caption.text.trim(),
          'category': category,
          'location': authorId == null ? location.text.trim() : '',
          'restaurantId': authorId == null ? widget.post.restaurantId : null,
          'businessRestaurantId': authorId == null
              ? widget.post.businessRestaurantId
              : null,
          'businessMenuItemId': productId,
        },
        method: 'PATCH',
        expectedUid: uid,
        checkSession: checkSession,
      );
      if (mounted &&
          store.profileUserId == uid &&
          store.accountSessionVersion == session) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              e is MediaFailure && e.code == 'story_menu_item_unavailable'
              ? l.itemUnavailable
              : e.toString(),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool canEdit(SocialStore store) =>
      uid != null &&
      uid == store.profileUserId &&
      !store.profileResolving &&
      session == store.accountSessionVersion &&
      (authorId == null || store.canPublishStory(uid, authorId));

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final l = AppLocalizations.of(context);
    final restaurant = store.managedBusiness(authorId);
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).editPost)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (restaurant != null) ...[
            StoryRestaurantIdentity(restaurant),
            const SizedBox(height: 16),
          ],
          AspectRatio(
            aspectRatio: widget.post.attachments.first.frameRatio,
            child: MediaCarousel(
              items: widget.post.attachments,
              playVideos: false,
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: caption,
            maxLength: 2201,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).caption,
            ),
          ),
          DropdownButtonFormField<String>(
            initialValue: category,
            items:
                {
                      category,
                      'Pasta',
                      'Pizza',
                      'Burgers',
                      'Sushi',
                      'Dessert',
                      'Coffee',
                      'Other',
                    }
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(categoryLabel(context, s)),
                      ),
                    )
                    .toList(),
            onChanged: busy ? null : (v) => setState(() => category = v!),
          ),
          const SizedBox(height: 16),
          if (authorId == null)
            TextField(
              controller: location,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).location,
              ),
            ),
          if (restaurant != null) ...[
            StoryProductField(
              restaurant: restaurant,
              selectedId: productId,
              onChanged: busy || !canEdit(store)
                  ? null
                  : (id) {
                      if (canEdit(store) && !busy) {
                        setState(() => productId = id);
                      }
                    },
            ),
            if (hasLegacyTag)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l.storyLegacyTagRemoval),
              ),
          ],
          if (!canEdit(store)) Text(l.storyBusinessUnavailable),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
            ),
          FilledButton(
            onPressed: busy || !canEdit(store) ? null : save,
            child: Text(
              busy
                  ? AppLocalizations.of(context).saving
                  : AppLocalizations.of(context).saveChanges,
            ),
          ),
        ],
      ),
    );
  }
}
