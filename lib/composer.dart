import 'account_device_writes.dart' show writeAccountData;
import 'account_closure_device.dart';
import 'restaurant_picker.dart';
import 'menu_item_detail.dart';
import 'restaurant_profile_repository.dart';
import 'business_story_details.dart';

import 'brand_icons.dart';
import 'l10n/app_localizations.dart';
import 'interface_labels.dart';

import 'dart:io';
import 'dart:ui' as ui;
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';

import 'inline_loading.dart';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'post_management.dart' show confirmedPublications, publicationSignals;
import 'social_models.dart';
import 'social_store.dart';
import 'widgets.dart';
import 'media_carousel.dart';

/// Read oriented image bounds without allocating a full-resolution bitmap.
Future<Size?> photoDisplaySize(String path) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return Size(descriptor.width.toDouble(), descriptor.height.toDouble());
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    // The server may support formats unavailable to this device.
    return null;
  }
}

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

Future<bool> openBusinessStory(
  BuildContext context,
  String restaurantId,
) async {
  if (ModalRoute.of(context)?.isCurrent == false) return false;
  final store = SocialScope.read(context);
  final uid = store.profileUserId;
  final l = AppLocalizations.of(context);
  if (uid == null || !store.canPublishStory(uid, restaurantId)) {
    notice(context, l.storyBusinessUnavailable);
    return false;
  }
  return await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => Scaffold(
            appBar: AppBar(title: Text(AppLocalizations.of(context).addStory)),
            body: SafeArea(
              child: CreateScreen(
                businessAuthor: (uid: uid, restaurantId: restaurantId),
                onPublished: () => Navigator.of(context).pop(true),
              ),
            ),
          ),
        ),
      ) ??
      false;
}

class CreateScreen extends StatefulWidget {
  const CreateScreen({
    super.key,
    required this.onPublished,
    this.active = true,
    this.mediaPicker,
    this.businessAuthor,
  });
  final bool active;
  final Future<List<PostMedia>> Function(int remaining)? mediaPicker;
  final VoidCallback onPublished;
  final ({String uid, String restaurantId})? businessAuthor;
  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen>
    with WidgetsBindingObserver {
  final caption = TextEditingController(),
      location = TextEditingController(),
      tags = TextEditingController();
  final media = <PostMedia>[];
  final mediaButtonKey = GlobalKey();
  final captionFocus = FocusNode();
  bool captionMissing = false;
  bool busy = false, previewing = false;
  String? publishError;
  String? draftPostId;
  Timer? draftTimer;
  String? draftOwner;
  int draftEpoch = 0;
  bool draftLoaded = false,
      restoringDraft = false,
      legacyDraftAvailable = false,
      mismatchedDraft = false;
  late final businessAuthor = widget.businessAuthor;
  int? businessSession;
  String? get authorId => businessAuthor?.restaurantId;
  String? get draftKey => switch (draftOwner) {
    final uid? =>
      '${storyDraftPrefix(uid)}${authorId == null ? 'personal' : 'business.$authorId'}',
    null => null,
  };
  bool get hasDraft =>
      draftPostId != null ||
      caption.text.isNotEmpty ||
      tags.text.isNotEmpty ||
      location.text.isNotEmpty ||
      media.isNotEmpty ||
      businessRestaurantId != null ||
      businessMenuItemId != null ||
      category != 'Pasta';

  bool sameDraft(int epoch) => mounted && draftEpoch == epoch;
  bool canUseDraft(SocialStore store) =>
      !mismatchedDraft &&
      (authorId == null || businessSession == store.accountSessionVersion) &&
      store.canPublishStory(draftOwner, authorId);

  bool mayEdit(int epoch) =>
      sameDraft(epoch) && canUseDraft(SocialScope.read(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = SocialScope.of(context);
    if (businessAuthor != null) businessSession ??= store.accountSessionVersion;
    final owner = businessAuthor?.uid ?? store.profileUserId;
    if (!draftLoaded || draftOwner != owner) {
      saveDraft(immediately: true);
      restoringDraft = true;
      draftTimer?.cancel();
      draftEpoch++;
      captionMissing = false;
      caption.clear();
      tags.clear();
      location.clear();
      media.clear();
      draftPostId = null;
      category = 'Pasta';
      businessRestaurantId = null;
      businessMenuItemId = null;
      selectedRestaurant = null;
      busy = previewing = legacyDraftAvailable = mismatchedDraft = false;
      publishError = null;
      draftOwner = owner;
      draftLoaded = true;
      unawaited(restoreDraft(owner, draftEpoch));
    }
  }

  Future<void> restoreDraft(String? owner, int epoch) async {
    final key = draftKey;
    try {
      if (key == null || closingAccountsOnDevice.contains(owner)) return;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (!sameDraft(epoch) || closingAccountsOnDevice.contains(owner)) return;
      legacyDraftAvailable = prefs.containsKey('mediaDraft.$owner');
      if (raw != null) {
        final draft = jsonDecode(raw) as Map<String, dynamic>;
        if (draft['authorRestaurantId'] == authorId) {
          applyDraft(draft);
        } else {
          mismatchedDraft = true;
        }
      }
    } catch (_) {
      /* An unreadable draft must not block creating a new one. */
    } finally {
      if (sameDraft(epoch)) {
        setState(() => restoringDraft = false);
        unawaited(loadDraftTag(epoch));
        unawaited(recover(epoch));
      }
    }
  }

  void applyDraft(Map<String, dynamic> value, {bool legacy = false}) {
    final attachments = (value['media'] as List)
        .map((m) => PostMedia.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    draftPostId = legacy ? null : value['id'];
    caption.text = value['caption'] ?? '';
    tags.text = value['tags'] ?? '';
    location.text = authorId == null ? value['location'] ?? '' : '';
    category = value['category'] ?? 'Pasta';
    final tag = value['businessRestaurantId'];
    final menuRestaurant = value['menuItemRestaurantId'] ?? tag;
    businessRestaurantId = authorId == null ? tag : null;
    businessMenuItemId =
        authorId == null ||
            (menuRestaurant == authorId && (tag == null || tag == authorId))
        ? value['businessMenuItemId']
        : null;
    media
      ..clear()
      ..addAll(attachments);
  }

  Future<void> loadDraftTag(int epoch) async {
    final id = businessRestaurantId;
    if (id == null || !sameDraft(epoch)) return;
    try {
      final row = await FirestoreRestaurantProfileRepository(
        db: SocialScope.read(context).remotePosts?.db,
      ).restaurant(id).first;
      if (sameDraft(epoch) && businessRestaurantId == id) {
        setState(() => selectedRestaurant = row);
      }
    } catch (_) {
      // Keep the saved tag ID for offline retries.
    }
  }

  Future<void> recoverLegacyDraft() async {
    final epoch = draftEpoch;
    final l = AppLocalizations.of(context);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.storyRecoverOlderDraft),
        content: Text(l.storyRecoverOlderDraftBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.storyRecoverDraft),
          ),
        ],
      ),
    );
    if (accepted != true || !mayEdit(epoch) || hasDraft) return;
    final key = draftKey;
    final oldKey = 'mediaDraft.$draftOwner';
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(oldKey);
      if (key == null || raw == null || !mayEdit(epoch) || hasDraft) return;
      restoringDraft = true;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final formerAuthor = decoded['authorRestaurantId'];
      if (formerAuthor != null && formerAuthor != authorId) {
        throw StateError('The saved draft belongs to another restaurant.');
      }
      applyDraft(decoded, legacy: true);
      await writeDraft(key, draftOwner!, draftSnapshot());
      await prefs.remove(oldKey);
      if (sameDraft(epoch)) {
        legacyDraftAvailable = false;
        unawaited(loadDraftTag(epoch));
      }
    } catch (_) {
      if (mounted && sameDraft(epoch)) notice(context, l.storyDraftSaveError);
    } finally {
      if (sameDraft(epoch)) setState(() => restoringDraft = false);
    }
  }

  String draftSnapshot() => jsonEncode({
    'id': draftPostId,
    'authorRestaurantId': authorId,
    'caption': caption.text,
    'tags': tags.text,
    'location': location.text,
    'category': category,
    'businessRestaurantId': businessRestaurantId,
    'businessMenuItemId': businessMenuItemId,
    if (authorId != null && businessMenuItemId != null)
      'menuItemRestaurantId': authorId,
    'media': media.map((m) => m.toJson()).toList(),
  });

  Future<void> writeDraft(String key, String owner, String? snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    if (closingAccountsOnDevice.contains(owner)) return;
    await writeAccountData(owner, () async {
      final saved = snapshot == null
          ? await prefs.remove(key)
          : await prefs.setString(key, snapshot);
      if (!saved) throw StateError('Could not save the draft.');
    });
  }

  void saveDraft({bool immediately = false}) {
    if (restoringDraft || mismatchedDraft) return;
    draftTimer?.cancel();
    final owner = draftOwner;
    final key = draftKey;
    if (key == null ||
        owner == null ||
        closingAccountsOnDevice.contains(owner)) {
      return;
    }
    final snapshot = hasDraft ? draftSnapshot() : null;
    Future<void> write() => writeDraft(key, owner, snapshot).catchError((_) {});

    if (immediately) {
      unawaited(write());
    } else {
      draftTimer = Timer(const Duration(milliseconds: 400), write);
    }
  }

  String category = 'Pasta';
  String? businessRestaurantId, businessMenuItemId;
  RestaurantProfileData? selectedRestaurant;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    caption.addListener(saveDraft);
    tags.addListener(saveDraft);
    location.addListener(saveDraft);
  }

  static const pickerDraftKey = 'mediaDraftPicker';

  Future<void> recover(int epoch) async {
    final key = draftKey;
    if (!Platform.isAndroid || key == null || !mayEdit(epoch)) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mayEdit(epoch) || busy || prefs.getString(pickerDraftKey) != key) {
      return;
    }
    setState(() => busy = true);
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.exception != null) throw lost.exception!;
      if (lost.files?.isNotEmpty ?? false) {
        await importFiles(lost.files!, epoch);
      }
    } catch (_) {
      if (mounted && sameDraft(epoch)) {
        notice(context, AppLocalizations.of(context).completion18);
      }
    } finally {
      if (prefs.getString(pickerDraftKey) == key) {
        await prefs.remove(pickerDraftKey);
      }
      if (sameDraft(epoch)) setState(() => busy = false);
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
    captionFocus.dispose();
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

  Future<void> importFiles(List<XFile> files, int epoch) async {
    if (!mayEdit(epoch)) return;
    final remaining = maxPostMedia - media.length;
    final picked = files.take(remaining).toList();
    final sizes = <XFile, Size?>{};
    final durations = <XFile, int>{};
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
          sizes[file] = validation.value.size;
          durations[file] = validation.value.duration.inMilliseconds;
          if (validation.value.duration > const Duration(seconds: 60)) {
            throw StateError('Each video must be 60 seconds or less.');
          }
        } finally {
          await validation.dispose();
        }
      } else {
        sizes[file] = await photoDisplaySize(file.path);
      }
    }
    final additions = <PostMedia>[];
    try {
      for (final file in picked) {
        final size = sizes[file];
        additions.add(
          PostMedia(
            await keepMedia(file),
            video: isVideo(file),
            durationMs: durations[file],
            width: size?.width.round(),
            height: size?.height.round(),
          ),
        );
      }
      if (mounted && mayEdit(epoch)) {
        setState(() {
          draftPostId = null;
          media.addAll(additions);
        });
        additions.clear();
        saveDraft(immediately: true);
        if (files.length > remaining) {
          notice(context, AppLocalizations.of(context).completion2);
        }
      }
    } finally {
      for (final item in additions) {
        try {
          await File(item.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<void> pick() async {
    final remaining = maxPostMedia - media.length;
    final epoch = draftEpoch;
    if (busy || remaining == 0 || !mayEdit(epoch)) return;
    final key = draftKey;
    final l = AppLocalizations.of(context);
    SharedPreferences? prefs;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      if (widget.mediaPicker != null) {
        final selected = await widget.mediaPicker!(remaining);
        if (mayEdit(epoch) && selected.isNotEmpty) {
          setState(() {
            draftPostId = null;
            media.addAll(selected.take(remaining));
          });
          saveDraft();
          if (mounted && selected.length > remaining) {
            notice(context, l.completion2);
          }
        }
      } else {
        if (Platform.isAndroid && key != null) {
          prefs = await SharedPreferences.getInstance();
          if (!mayEdit(epoch)) return;
          final storage = prefs;
          await writeAccountData(draftOwner, () async {
            if (!await storage.setString(pickerDraftKey, key)) {
              throw StateError(l.storyDraftSaveError);
            }
          });
        }
        if (!mayEdit(epoch)) return;
        final files = await ImagePicker().pickMultipleMedia(
          limit: remaining,
          maxWidth: 2000,
          imageQuality: 88,
          requestFullMetadata: false,
        );
        await importFiles(files, epoch);
      }
    } catch (e) {
      if (mounted && sameDraft(epoch)) {
        notice(
          context,
          e is StateError ? e.message : 'Could not add your media. Check photo access in Settings and try again.',
        );
      }
    } finally {
      if (prefs != null && prefs.getString(pickerDraftKey) == key) {
        await prefs.remove(pickerDraftKey);
      }
      if (sameDraft(epoch)) setState(() => busy = false);
    }
  }

  Future<void> preview() async {
    final epoch = draftEpoch;
    if (busy || previewing || !mayEdit(epoch)) return;
    final store = SocialScope.read(context);
    final author = store.managedBusiness(authorId);
    final l = AppLocalizations.of(context);
    final owner = draftOwner;
    final key = draftKey;
    if (media.isEmpty) {
      FocusScope.of(context).unfocus();
      final button = mediaButtonKey.currentContext;
      if (button != null) {
        unawaited(
          Scrollable.ensureVisible(
            button,
            alignment: .45,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          ),
        );
      }
      notice(context, l.completion11);
      return;
    }
    if (caption.text.trim().isEmpty) {
      setState(() => captionMissing = true);
      captionFocus.requestFocus();
      return;
    }
    if (!checkBusinessProduct(author)) return;
    FocusScope.of(context).unfocus();
    setState(() => previewing = true);
    final previewMedia = List<PostMedia>.of(media);
    final previewCaption = caption.text;
    final previewCategory = category;
    final previewTag = selectedRestaurant?.name;
    final previewProduct = author == null
        ? null
        : restaurantItems(author)
              .where((item) => item.id == businessMenuItemId)
              .firstOrNull;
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
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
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
                  StoryRestaurantIdentity(author),
                  const SizedBox(height: 8),
                ],
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: previewMedia.first.frameRatio,
                    child: MediaCarousel(items: previewMedia),
                  ),
                ),
                const SizedBox(height: 16),
                Text(previewCaption, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 10),
                Text(
                  '${categoryLabel(context, previewCategory)}${previewTag == null ? '' : ' · $previewTag'}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                if (previewProduct != null) ...[
                  const SizedBox(height: 8),
                  Text(previewProduct.name),
                ],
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
    if (!mounted || !sameDraft(epoch)) return;
    setState(() => previewing = false);
    if (accepted != true) return;
    if (!mayEdit(epoch)) {
      notice(context, l.storyBusinessUnavailable);
      return;
    }
    if (!checkBusinessProduct(store.managedBusiness(authorId))) return;
    setState(() {
      busy = true;
      publishError = null;
    });
    final hashtags = tags.text
        .split(RegExp(r'[\s,]+'))
        .where((t) => t.isNotEmpty)
        .map((t) => t.startsWith('#') ? t : '#$t')
        .join(' ');
    final postId = draftPostId ??=
        'post-${DateTime.now().microsecondsSinceEpoch}';
    draftTimer?.cancel();
    try {
      if (key != null && owner != null) {
        await writeDraft(key, owner, draftSnapshot());
      }
    } catch (_) {
      if (sameDraft(epoch)) {
        setState(() {
          busy = false;
          publishError = l.storyDraftSaveError;
        });
      }
      return;
    }
    if (!mayEdit(epoch)) {
      if (sameDraft(epoch)) setState(() => busy = false);
      return;
    }
    final currentBusiness = store.managedBusiness(authorId);
    if (!checkBusinessProduct(currentBusiness)) {
      setState(() => busy = false);
      return;
    }
    final saved = await store.publish(
      FoodPost(
        id: postId,
        author: 'me',
        authorRestaurantId: authorId,
        attachments: List.of(media),
        caption:
            '${caption.text.trim()}${hashtags.isEmpty ? '' : '\n$hashtags'}',
        category: category,
        restaurantId: null,
        businessRestaurantId: currentBusiness == null
            ? businessRestaurantId
            : null,
        businessMenuItemId: businessMenuItemId,
        location: currentBusiness?.storyLocation ?? location.text.trim(),
        local: true,
        createdAt: DateTime.now(),
      ),
      expectedUid: owner,
    );
    if (!mounted || !sameDraft(epoch) || store.profileUserId != owner) return;
    if (saved) {
      confirmedPublications[postId] = DateTime.now();
      publicationSignals.value++;
    }
    if (!saved) {
      setState(() {
        busy = false;
        publishError = switch (store.storyPublishErrorCode) {
          'story_menu_item_unavailable' => l.itemUnavailable,
          'business_story_restaurant_mismatch' => l.storyBusinessUnavailable,
          _ => store.error ?? l.storyPublishError,
        };
      });
      return;
    }
    restoringDraft = true;
    setState(() {
      draftPostId = null;
      media.clear();
      captionMissing = false;
      caption.clear();
      tags.clear();
      location.clear();
      category = 'Pasta';
      businessRestaurantId = null;
      businessMenuItemId = null;
      selectedRestaurant = null;
    });
    notice(
      context,
      store.remotePosts == null ? l.storySavedLocally : l.storyPublished,
    );
    try {
      if (key != null && owner != null) await writeDraft(key, owner, null);
    } catch (_) {
      // The confirmed post keeps its original retry ID if storage is unavailable.
    }
    if (!sameDraft(epoch) || store.profileUserId != owner) return;
    setState(() => restoringDraft = busy = false);
    widget.onPublished();
  }

  bool checkBusinessProduct(RestaurantProfileData? restaurant) {
    if (restaurant == null ||
        businessMenuItemId == null ||
        restaurantItems(restaurant)
            .any((item) => item.id == businessMenuItemId)) {
      return true;
    }
    setState(() => businessMenuItemId = null);
    saveDraft();
    notice(context, AppLocalizations.of(context).itemUnavailable);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final store = SocialScope.of(context);
    final l = AppLocalizations.of(context);
    final author = store.managedBusiness(authorId);
    if (!canUseDraft(store)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            mismatchedDraft
                ? l.storyDraftIdentityMismatch
                : l.storyBusinessUnavailable,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (restoringDraft) return const Center(child: CircularProgressIndicator());
    return _form(context, store, author);
  }

  Widget _form(
    BuildContext context,
    SocialStore store,
    RestaurantProfileData? author,
  ) => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _fields(context, store, author),
    ),
  );

  List<Widget> _fields(
    BuildContext context,
    SocialStore store,
    RestaurantProfileData? author,
  ) {
    return [
      Text(
        author == null
            ? AppLocalizations.of(context).storyHeading
            : AppLocalizations.of(context).storyBusinessHeading,
        style: Theme.of(context).textTheme.headlineMedium!
            .copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.1),
      ),
      if (author == null) ...[
        const SizedBox(height: 8),
        Text(
          AppLocalizations.of(context).storyBody,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
      if (author != null) ...[
        const SizedBox(height: 16),
        StoryRestaurantIdentity(author),
      ],
      if (legacyDraftAvailable && !hasDraft)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: recoverLegacyDraft,
            child: Text(AppLocalizations.of(context).storyRecoverOlderDraft),
          ),
        ),
      const SizedBox(height: 16),
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: media.isEmpty
            ? ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 20,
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
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        key: mediaButtonKey,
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
            : AspectRatio(
                aspectRatio: media.first.frameRatio,
                child: MediaCarousel(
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
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                '${media.length}/6 · ${AppLocalizations.of(context).dirMediaSelected}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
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
              // The same photo may occupy more than one carousel slot.
              key: ValueKey((
                media[i].path,
                media.take(i).where((m) => m.path == media[i].path).length,
              )),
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
      SizedBox(height: media.isEmpty ? 20 : 12),
      TextField(
        enabled: !busy,
        controller: caption,
        focusNode: captionFocus,
        onChanged: (value) {
          if (captionMissing && value.trim().isNotEmpty) {
            setState(() => captionMissing = false);
          }
        },
        maxLines: 3,
        maxLength: 2000,
        decoration: InputDecoration(
          errorText: captionMissing
              ? AppLocalizations.of(context).completion3
              : null,
          errorMaxLines: 3,
          alignLabelWithHint: true,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelText: AppLocalizations.of(context).ui99,
          hintText: author == null
              ? AppLocalizations.of(context).ui84
              : AppLocalizations.of(context).storyBusinessCaption,
        ),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        isExpanded: true,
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
      if (author != null)
        StoryProductField(
          key: const ValueKey('composer-item'),
          restaurant: author,
          selectedId: businessMenuItemId,
          onChanged: busy
              ? null
              : (id) {
                  if (!mayEdit(draftEpoch) || busy || previewing) return;
                  final current = store.managedBusiness(authorId);
                  if (id != null &&
                      (current == null ||
                          !restaurantItems(current)
                              .any((item) => item.id == id))) {
                    notice(
                      context,
                      AppLocalizations.of(context).itemUnavailable,
                    );
                    return;
                  }
                  setState(() => businessMenuItemId = id);
                  saveDraft();
                },
        ),
      if (author == null) ...[
        ListTile(
          key: const ValueKey('composer-restaurant'),
          tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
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
              : selectedRestaurant!.location.trim().isEmpty
              ? null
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
                  final epoch = draftEpoch;
                  final row = await pickRestaurant(
                    context,
                    selectedId: businessRestaurantId,
                  );
                  if (row == null || !mayEdit(epoch)) return;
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
                    final epoch = draftEpoch;
                    final restaurant = selectedRestaurant!;
                    final item = await pickMenuItem(
                      context,
                      restaurant,
                      selectedId: businessMenuItemId,
                    );
                    if (item != null &&
                        mayEdit(epoch) &&
                        selectedRestaurant?.id == restaurant.id) {
                      setState(() => businessMenuItemId = item.id);
                      saveDraft();
                    }
                  },
          ),
          if (authorId == null &&
              !store.isBusinessContext &&
              businessMenuItemId != null)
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
            floatingLabelBehavior: FloatingLabelBehavior.always,
            labelText: AppLocalizations.of(context).ui39,
            hintText: AppLocalizations.of(context).ui45,
          ),
        ),
      ],
      const SizedBox(height: 16),
      TextField(
        enabled: !busy,
        controller: tags,
        textInputAction: TextInputAction.done,
        maxLength: 200,
        decoration: InputDecoration(
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelText: AppLocalizations.of(context).hashtags,
          hintText: '#Pastalovers #HiddenGems',
        ),
      ),
      const SizedBox(height: 12),
      if (busy)
        InlineLoading(
          value: switch (SocialScope.of(context).uploadProgress) {
            final p when p > 0 && p < 1 => p,
            _ => null,
          },
        ),
      if (publishError case final error?) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        const SizedBox(height: 8),
      ],
      FilledButton(
        onPressed: busy ? null : preview,
        child: Text(
          busy
              ? AppLocalizations.of(context).preparing
              : AppLocalizations.of(context).previewPost,
        ),
      ),
    ];
  }
}
