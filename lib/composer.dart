import 'account_closure_device.dart';
import 'restaurant_picker.dart';
import 'menu_item_detail.dart';
import 'restaurant_profile_repository.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'dart:io';
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'post_management.dart' show confirmedPublications, publicationSignals;
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'media_carousel.dart';

Future<String> keepMedia(XFile file) async {
  final dir = await getApplicationDocumentsDirectory();
  final ext = file.path.split('.').last.toLowerCase();
  final safeExt = RegExp(r'^[a-z0-9]{1,6}$').hasMatch(ext) ? ext : 'jpg';
  final folder = Directory('${dir.path}/dishcrave-media');
  await folder.create(recursive: true);
  final target =
      '${folder.path}/${DateTime.now().microsecondsSinceEpoch}.$safeExt';
  await file.saveTo(target);
  return target;
}

class CreateScreen extends StatefulWidget {
  const CreateScreen({
    super.key,
    required this.onPublished,
    this.active = true,
    this.mediaPicker,
  });
  final bool active;
  final Future<List<PostMedia>> Function(int remaining)? mediaPicker;
  final VoidCallback onPublished;
  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen>
    with WidgetsBindingObserver {
  final caption = TextEditingController(),
      location = TextEditingController(),
      tags = TextEditingController();
  final media = <PostMedia>[];
  bool busy = false, previewing = false;
  String? draftPostId;
  Timer? draftTimer;
  String? draftOwner;
  bool draftLoaded = false, restoringDraft = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = SocialScope.of(context).profileUserId;
    if (!draftLoaded || draftOwner != owner) {
      restoringDraft = true;
      draftTimer?.cancel();
      caption.clear();
      tags.clear();
      location.clear();
      media.clear();
      draftPostId = null;
      category = 'Pasta';
      restaurantId = null;
      businessRestaurantId = null;
      businessMenuItemId = null;
      selectedRestaurant = null;
      restoringDraft = false;
      draftOwner = owner;
      draftLoaded = true;
      restoreDraft(owner);
    }
  }

  Future<void> restoreDraft(String? owner) async {
    if (owner == null || closingAccountsOnDevice.contains(owner)) return;
    final prefs = await SharedPreferences.getInstance();
    if (closingAccountsOnDevice.contains(owner)) return;
    final raw = prefs.getString('mediaDraft.$owner');
    if (!mounted || owner != draftOwner || raw == null) return;
    try {
      final value = jsonDecode(raw) as Map<String, dynamic>;
      restoringDraft = true;
      setState(() {
        draftPostId = value['id'];
        caption.text = value['caption'] ?? '';
        tags.text = value['tags'] ?? '';
        location.text = value['location'] ?? '';
        category = value['category'] ?? 'Pasta';
        restaurantId = null; // Legacy fictional tags are never reassigned to real businesses.
        businessRestaurantId = value['businessRestaurantId'];
        businessMenuItemId = value['businessMenuItemId'];
        media
          ..clear()
          ..addAll(
            (value['media'] as List).map(
              (m) => PostMedia.fromJson(Map<String, dynamic>.from(m)),
            ),
          );
      });
      if (businessRestaurantId != null) {
        final restoredId = businessRestaurantId!;
        final row = await FirestoreRestaurantProfileRepository()
            .restaurant(restoredId)
            .first;
        if (mounted &&
            owner == draftOwner &&
            businessRestaurantId == restoredId) {
          setState(() => selectedRestaurant = row);
        }
      }
      restoringDraft = false;
      saveDraft();
    } catch (_) {
      restoringDraft = false;
      /* An unreadable draft must not block creating a new one. */
    }
  }

  void saveDraft({bool immediately = false}) {
    if (restoringDraft) return;
    draftTimer?.cancel();
    final owner = draftOwner;
    if (owner == null || closingAccountsOnDevice.contains(owner)) return;
    final snapshot = jsonEncode({
      'id': draftPostId,
      'caption': caption.text,
      'tags': tags.text,
      'location': location.text,
      'category': category,
      'restaurantId': restaurantId,
      'businessRestaurantId': businessRestaurantId,
      'businessMenuItemId': businessMenuItemId,
      'media': media.map((m) => m.toJson()).toList(),
    });
    Future<void> write() async {
      final prefs = await SharedPreferences.getInstance();
      if (closingAccountsOnDevice.contains(owner)) return;
      await prefs.setString('mediaDraft.$owner', snapshot);
    }

    if (immediately) {
      unawaited(write());
    } else {
      draftTimer = Timer(const Duration(milliseconds: 400), write);
    }
  }

  String category = 'Pasta';
  int? restaurantId;
  String? businessRestaurantId, businessMenuItemId;
  RestaurantProfileData? selectedRestaurant;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    caption.addListener(saveDraft);
    tags.addListener(saveDraft);
    location.addListener(saveDraft);
    recover();
  }

  Future<void> recover() async {
    if (!Platform.isAndroid) return;
    setState(() => busy = true);
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.exception != null) throw lost.exception!;
      if (lost.files?.isNotEmpty ?? false) {
        await importFiles(lost.files!);
      }
    } catch (_) {
      if (mounted) {
        notice(context, AppLocalizations.of(context).completion18);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      saveDraft(immediately: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    saveDraft(immediately: true);
    caption.removeListener(saveDraft);
    tags.removeListener(saveDraft);
    location.removeListener(saveDraft);
    caption.dispose();
    location.dispose();
    tags.dispose();
    super.dispose();
  }

  bool isVideo(XFile file) =>
      file.mimeType?.startsWith('video/') == true ||
      RegExp(
        r'\.(mp4|mov|m4v|webm|avi|mkv|3gp|mpeg|mpg)$',
        caseSensitive: false,
      ).hasMatch(file.path);

  Future<void> importFiles(List<XFile> files) async {
    final remaining = maxPostMedia - media.length;
    final picked = files.take(remaining).toList();
    // Validate the entire batch before adding any of it to the draft.
    for (final file in picked) {
      if (await file.length() > (isVideo(file) ? 100 : 15) * 1024 * 1024) {
        throw StateError(
          'Photos must be at most 15 MB; videos at most 100 MB.',
        );
      }
      if (isVideo(file)) {
        final validation = VideoPlayerController.file(File(file.path));
        try {
          await validation.initialize();
          if (validation.value.duration > const Duration(seconds: 60)) {
            throw StateError('Each video must be 60 seconds or less.');
          }
        } finally {
          await validation.dispose();
        }
      }
    }
    final additions = <PostMedia>[];
    try {
      for (final file in picked) {
        additions.add(PostMedia(await keepMedia(file), video: isVideo(file)));
      }
    } catch (_) {
      for (final item in additions) {
        try {
          await File(item.path).delete();
        } catch (_) {}
      }
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      draftPostId = null;
      media.addAll(additions);
    });
    saveDraft();
    if (files.length > remaining) {
      notice(
        context,
        'A post can have up to 6 photos and videos. Only the first $remaining were added.',
      );
    }
  }

  Future<void> pick() async {
    final remaining = maxPostMedia - media.length;
    if (busy || remaining == 0) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      if (widget.mediaPicker != null) {
        final selected = await widget.mediaPicker!(remaining);
        if (mounted) {
          setState(() {
            draftPostId = null;
            media.addAll(selected.take(remaining));
          });
          saveDraft();
          if (selected.length > remaining) {
            notice(context, AppLocalizations.of(context).completion2);
          }
        }
      } else {
        final files = await ImagePicker().pickMultipleMedia(
          limit: remaining,
          maxWidth: 2000,
          imageQuality: 88,
          requestFullMetadata: false,
        );
        await importFiles(files);
      }
    } catch (e) {
      if (mounted) {
        notice(
          context,
          e is StateError ? e.message : 'Could not add your media. Check photo access in Settings and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> preview() async {
    final store = SocialScope.of(context);
    final author = store.activeBusiness;
    final principal = store.authorContext;
    if (principal.business && author == null) {
      notice(context, AppLocalizations.of(context).bdRestricted);
      return;
    }
    if (media.isEmpty) {
      notice(context, AppLocalizations.of(context).completion11);
      return;
    }
    if (caption.text.trim().isEmpty) {
      notice(context, AppLocalizations.of(context).completion3);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => previewing = true);
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context).previewHeading,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.1,
                  ),
                ),
                const SizedBox(height: 16),
                if (author != null) ...[
                  Text(
                    author.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                ],
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 260,
                    child: MediaCarousel(items: List.of(media)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(caption.text, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 10),
                Text(
                  '$category${selectedRestaurant == null ? '' : ' · ${selectedRestaurant!.name}'}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AppLocalizations.of(context).completion49,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(AppLocalizations.of(context).publishStory),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() => previewing = false);
    if (accepted != true) return;
    if (store.authorContext != principal) {
      notice(context, AppLocalizations.of(context).bdRestricted);
      return;
    }
    setState(() => busy = true);
    final hashtags = tags.text
        .split(RegExp(r'[\s,]+'))
        .where((t) => t.isNotEmpty)
        .map((t) => t.startsWith('#') ? t : '#$t')
        .join(' ');
    final s = SocialScope.of(context);
    draftPostId ??= 'post-${DateTime.now().microsecondsSinceEpoch}';
    saveDraft();
    final saved = await s.publish(
      FoodPost(
        id: draftPostId ??= 'post-${DateTime.now().microsecondsSinceEpoch}',
        author: 'me',
        authorRestaurantId: author?.id,
        attachments: List.of(media),
        caption:
            '${caption.text.trim()}${hashtags.isEmpty ? '' : '\n$hashtags'}',
        category: category,
        restaurantId: null,
        businessRestaurantId: businessRestaurantId,
        businessMenuItemId: businessMenuItemId,
        location: location.text.trim(),
        local: true,
        createdAt: DateTime.now(),
      ),
    );
    if (!mounted) return;
    if (saved) {
      confirmedPublications[draftPostId!] = DateTime.now();
      publicationSignals.value++;
    }
    if (!saved) {
      setState(() => busy = false);
      notice(context, s.error ?? 'Could not save your post. Please try again.');
      return;
    }
    setState(() {
      busy = false;
      draftPostId = null;
      media.clear();
      caption.clear();
      tags.clear();
      location.clear();
      restaurantId = null;
      businessRestaurantId = null;
      businessMenuItemId = null;
      selectedRestaurant = null;
    });
    notice(context, s.error ?? 'Your story is published.');
    draftTimer?.cancel();
    if (draftOwner != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('mediaDraft.$draftOwner');
    }
    widget.onPublished();
  }

  @override
  Widget build(BuildContext context) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
    children: [
      Text(
        AppLocalizations.of(context).storyHeading,
        style: Theme.of(context).textTheme.headlineMedium!
            .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
      ),
      const SizedBox(height: 8),
      Text(
        AppLocalizations.of(context).storyBody,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 24),
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: media.isEmpty ? null : 280,
          child: media.isEmpty
              ? ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BrandIcon(
                          Icons.add_photo_alternate_outlined,
                          size: 45,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          AppLocalizations.of(context).ui94,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          AppLocalizations.of(context).sixMedia,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: busy ? null : pick,
                          icon: const BrandIcon(
                            Icons.collections_outlined,
                            size: 18,
                          ),
                          label: Text(AppLocalizations.of(context).chooseMedia),
                        ),
                      ],
                    ),
                  ),
                )
              : MediaCarousel(
                  items: List.of(media),
                  active: widget.active && !previewing && !busy,
                  onRemove: busy
                      ? null
                      : (index) {
                          setState(() {
                            draftPostId = null;
                            media.removeAt(index);
                          });
                          saveDraft();
                        },
                ),
        ),
      ),
      if (media.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${media.length}/6 · ${AppLocalizations.of(context).dirMediaSelected}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: busy || media.length == maxPostMedia ? null : pick,
                icon: const BrandIcon(Icons.add, size: 18),
                label: Text(
                  media.length == maxPostMedia
                      ? AppLocalizations.of(context).limitReached
                      : AppLocalizations.of(context).addMore,
                ),
              ),
            ],
          ),
        ),
      if (media.length > 1) ...[
        Text(
          AppLocalizations.of(context).reorder,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        SizedBox(
          height: 80,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            itemCount: media.length,
            onReorderItem: (oldIndex, newIndex) {
              if (busy) return;
              setState(() {
                final item = media.removeAt(oldIndex);
                media.insert(newIndex, item);
                draftPostId = null;
              });
              saveDraft();
            },
            itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
              key: ValueKey(media[i].path),
              index: i,
              enabled: !busy,
              child: Container(
                width: 68,
                margin: const EdgeInsetsDirectional.only(
                  end: 8,
                  top: 8,
                  bottom: 8,
                ),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (media[i].video)
                      BrandIcon(
                        Icons.videocam_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    else
                      FoodImage(media[i].path),
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: CircleAvatar(
                        radius: 9,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
      const SizedBox(height: 20),
      TextField(
        enabled: !busy,
        controller: caption,
        maxLines: 3,
        maxLength: 2000,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).ui99,
          hintText: AppLocalizations.of(context).ui84,
        ),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: category,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).foodCategory,
        ),
        items:
            ['Pasta', 'Burgers', 'Pizza', 'Sushi', 'Dessert', 'Coffee', 'Other']
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(categoryLabel(context, v)),
                  ),
                )
                .toList(),
        onChanged: busy
            ? null
            : (v) {
                setState(() => category = v!);
                saveDraft();
              },
      ),
      const SizedBox(height: 16),
      ListTile(
        key: const ValueKey('composer-restaurant'),
        tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        leading: Icon(
          Icons.storefront_outlined,
          color: Theme.of(context).colorScheme.tertiary,
        ),
        title: Text(
          selectedRestaurant?.name ??
              AppLocalizations.of(context).dirChooseRestaurant,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: selectedRestaurant == null
            ? Text(AppLocalizations.of(context).dirGeneralPost)
            : Text(
                selectedRestaurant!.location,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
        trailing: businessRestaurantId == null
            ? const Icon(Icons.search)
            : IconButton(
                tooltip: AppLocalizations.of(context).dirRemove,
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          businessRestaurantId = null;
                          businessMenuItemId = null;
                          selectedRestaurant = null;
                        });
                        saveDraft();
                      },
                icon: const Icon(Icons.close),
              ),
        onTap: busy
            ? null
            : () async {
                final row = await pickRestaurant(
                  context,
                  selectedId: businessRestaurantId,
                );
                if (row == null || !mounted) return;
                setState(() {
                  selectedRestaurant = row;
                  businessRestaurantId = row.id;
                  businessMenuItemId = null;
                });
                saveDraft();
              },
      ),
      if (selectedRestaurant != null) ...[
        const SizedBox(height: 16),
        ListTile(
          key: const ValueKey('composer-item'),
          tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          leading: const Icon(Icons.restaurant_outlined),
          title: Text(
            restaurantItems(selectedRestaurant!)
                    .where((i) => i.id == businessMenuItemId)
                    .firstOrNull
                    ?.name ??
                AppLocalizations.of(context).dirMenuItem,
          ),
          trailing: businessMenuItemId == null
              ? const Icon(Icons.search)
              : IconButton(
                  tooltip: AppLocalizations.of(context).cancel,
                  onPressed: busy
                      ? null
                      : () {
                          setState(() => businessMenuItemId = null);
                          saveDraft();
                        },
                  icon: const Icon(Icons.close),
                ),
          onTap: busy
              ? null
              : () async {
                  final item = await pickMenuItem(
                    context,
                    selectedRestaurant!,
                    selectedId: businessMenuItemId,
                  );
                  if (item != null && mounted) {
                    setState(() => businessMenuItemId = item.id);
                    saveDraft();
                  }
                },
        ),
        if (businessMenuItemId != null)
          TextButton.icon(
            onPressed: busy
                ? null
                : () {
                    saveDraft(immediately: true);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => MenuItemDetail(
                          restaurantId: businessRestaurantId!,
                          itemId: businessMenuItemId!,
                        ),
                      ),
                    );
                  },
            icon: Icon(
              Icons.rate_review_outlined,
              color: Theme.of(context).colorScheme.tertiary,
            ),
            label: Text(AppLocalizations.of(context).itemWriteReview),
          ),
      ],
      const SizedBox(height: 16),
      TextField(
        enabled: !busy,
        controller: location,
        textInputAction: TextInputAction.next,
        maxLength: 100,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).ui39,
          hintText: AppLocalizations.of(context).ui45,
        ),
      ),
      const SizedBox(height: 16),
      TextField(
        enabled: !busy,
        controller: tags,
        textInputAction: TextInputAction.done,
        maxLength: 200,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).hashtags,
          hintText: '#Pastalovers #HiddenGems',
        ),
      ),
      const SizedBox(height: 12),
      if (busy)
        LinearProgressIndicator(value: SocialScope.of(context).uploadProgress),
      FilledButton(
        onPressed: busy ? null : preview,
        child: Text(
          busy
              ? AppLocalizations.of(context).preparing
              : AppLocalizations.of(context).previewPost,
        ),
      ),
    ],
  );
}
