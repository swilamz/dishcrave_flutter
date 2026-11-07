import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import 'data.dart';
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

class _CreateScreenState extends State<CreateScreen> {
  final caption = TextEditingController(),
      location = TextEditingController(),
      tags = TextEditingController();
  final media = <PostMedia>[];
  bool busy = false, previewing = false;
  String category = 'Pasta';
  int? restaurantId;
  @override
  void initState() {
    super.initState();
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
        notice(
          context,
          'Could not recover your media. Please select it again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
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
      if (await file.length() > 100 * 1024 * 1024) {
        throw StateError('Each file must be smaller than 100 MB.');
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
    setState(() => media.addAll(additions));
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
          setState(() => media.addAll(selected.take(remaining)));
          if (selected.length > remaining) {
            notice(context, 'A post can have up to 6 photos and videos.');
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
    if (media.isEmpty) {
      notice(context, 'Choose a photo or video first.');
      return;
    }
    if (caption.text.trim().isEmpty) {
      notice(context, 'Add a caption to tell your food story.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => previewing = true);
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('One last look', style: heading),
                const SizedBox(height: 16),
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
                  '$category${restaurantId == null ? '' : '  ·  ${restaurants.firstWhere((r) => r.id == restaurantId).name}'}',
                  style: const TextStyle(color: teal),
                ),
                const SizedBox(height: 16),
                const Text(
                  'This post will be saved in your local preview. It is not shared online.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Publish to preview'),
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
    setState(() => busy = true);
    final hashtags = tags.text
        .split(RegExp(r'[\s,]+'))
        .where((t) => t.isNotEmpty)
        .map((t) => t.startsWith('#') ? t : '#$t')
        .join(' ');
    final s = SocialScope.of(context);
    final saved = await s.publish(
      FoodPost(
        id: 'local-${DateTime.now().microsecondsSinceEpoch}',
        author: 'me',
        attachments: List.of(media),
        caption:
            '${caption.text.trim()}${hashtags.isEmpty ? '' : '\n$hashtags'}',
        category: category,
        restaurantId: restaurantId,
        location: location.text.trim(),
        local: true,
      ),
    );
    if (!mounted) return;
    if (!saved) {
      setState(() => busy = false);
      notice(context, s.error ?? 'Could not save your post. Please try again.');
      return;
    }
    setState(() {
      busy = false;
      media.clear();
      caption.clear();
      tags.clear();
      location.clear();
      restaurantId = null;
    });
    notice(context, s.error ?? 'Your story is published in this preview.');
    widget.onPublished();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
    children: [
      const Text('A story worth sharing.', style: heading),
      const SizedBox(height: 8),
      const Text(
        'The first bite. The perfect light. Your point of view.',
        style: TextStyle(color: muted, height: 1.5),
      ),
      const SizedBox(height: 24),
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: media.isEmpty ? null : 280,
          child: media.isEmpty
              ? ColoredBox(
                  color: soft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 45,
                          color: teal,
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'What’s on your table?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'Up to 6 photos and videos, in any mix',
                          style: TextStyle(color: muted),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: busy ? null : pick,
                          icon: const Icon(
                            Icons.collections_outlined,
                            size: 18,
                          ),
                          label: const Text('Choose media'),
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
                      : (index) => setState(() => media.removeAt(index)),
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
                  '${media.length}/6 selected',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ),
              TextButton.icon(
                onPressed: busy || media.length == maxPostMedia ? null : pick,
                icon: const Icon(Icons.add, size: 18),
                label: Text(
                  media.length == maxPostMedia ? 'Limit reached' : 'Add more',
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 20),
      TextField(
        controller: caption,
        maxLines: 3,
        maxLength: 2000,
        decoration: const InputDecoration(
          labelText: 'Your story',
          hintText: 'Tell us what made it memorable…',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: tags,
        maxLength: 200,
        decoration: const InputDecoration(
          labelText: 'Hashtags',
          hintText: '#Pastalovers #HiddenGems',
        ),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: category,
        decoration: const InputDecoration(labelText: 'Food category'),
        items: [
          'Pasta',
          'Burgers',
          'Pizza',
          'Sushi',
          'Dessert',
          'Coffee',
          'Other',
        ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: (v) => setState(() => category = v!),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<int>(
        key: ValueKey(restaurantId),
        initialValue: restaurantId,
        decoration: const InputDecoration(
          labelText: 'Tag a restaurant (optional)',
        ),
        items: [
          const DropdownMenuItem<int>(value: -1, child: Text('No restaurant')),
          ...restaurants.map(
            (r) => DropdownMenuItem(value: r.id, child: Text(r.name)),
          ),
        ],
        onChanged: (v) => setState(() => restaurantId = v == -1 ? null : v),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: location,
        maxLength: 100,
        decoration: const InputDecoration(
          labelText: 'Location (optional)',
          hintText: 'Neighborhood or city',
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy ? null : preview,
        child: Text(busy ? 'Preparing your story…' : 'Preview post'),
      ),
    ],
  );
}
