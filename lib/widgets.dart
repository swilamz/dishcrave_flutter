import 'dish_plate_icon.dart';
import 'l10n/app_localizations.dart';
import 'brand_icons.dart';
import 'clickable_avatar.dart';
import 'interface_labels.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'data.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'local_media_client.dart';
import 'remote_media_image.dart';

const muted = Color(0xFF647470);
const soft = Color(0xFFF0EDE3);
const heading = TextStyle(
  fontSize: 30,
  fontWeight: FontWeight.w700,
  letterSpacing: -1.1,
  color: ink,
);

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.width = 158});
  final double width;
  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: ColorFilter.mode(
      Theme.of(context).colorScheme.primary,
      BlendMode.srcIn,
    ),
    child: Image.asset(
      'assets/dishcrave-logo.png',
      width: width,
      semanticLabel: 'Dishcrave',
    ),
  );
}

class FoodImage extends StatelessWidget {
  const FoodImage(this.path, {super.key, this.fit = BoxFit.cover});
  final String path;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    Widget failure(BuildContext c, Object e, StackTrace? s) => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: BrandIcon(
          Icons.broken_image_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    if (path.startsWith('local-media:')) {
      return RemoteMediaImage(path.substring(12), fit: fit);
    }
    return path.startsWith('assets/')
        ? Image.asset(
            path,
            fit: fit,
            cacheWidth: 1000,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: failure,
          )
        : Image.file(
            File(path),
            fit: fit,
            cacheWidth: 1000,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: failure,
          );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(
    this.name, {
    super.key,
    this.size = 42,
    this.photo = '',
    this.onTap,
  });
  final String name, photo;
  final double size;
  final Future<void> Function()? onTap;
  @override
  Widget build(BuildContext context) {
    final image = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: .18),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(3),
      child: ClipOval(
        child: photo.isEmpty
            ? ColoredBox(
                color: Theme.of(context).colorScheme.primary,
                child: Center(
                  child: Text(
                    name.isEmpty ? 'D' : name[0].toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: size * .4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : photo.startsWith('local-media:')
            ? RemoteMediaImage(
                photo.substring(12),
                thumbnail: true,
                fallback: Avatar(name, size: size),
              )
            : FoodImage(photo),
      ),
    );
    return onTap == null
        ? image
        : ClickableAvatar(label: name, onTap: onTap!, child: image);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.title, this.subtitle, {super.key, this.icon});
  final String title, subtitle;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
    child: Column(
      children: [
        if (icon == null)
          DishPlateIcon(size: 30, color: Theme.of(context).colorScheme.primary)
        else
          BrandIcon(
            icon,
            size: 34,
            color: Theme.of(context).colorScheme.primary,
          ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
            ),
          ),
        ),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
      ],
    ),
  );
}

class CategoryStrip extends StatelessWidget {
  const CategoryStrip({
    super.key,
    required this.selected,
    required this.onSelect,
  });
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 88 + (MediaQuery.textScalerOf(context).scale(12) - 12) * 1.8,
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      scrollDirection: Axis.horizontal,
      itemCount: foodCategories.length,
      separatorBuilder: (_, _) => const SizedBox(width: 18),
      itemBuilder: (context, i) {
        final c = foodCategories[i];
        final active = selected == c.name;
        return Column(
          children: [
            Semantics(
              label: categoryLabel(context, c.name),
              selected: active,
              button: true,
              child: Material(
                color: active
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelect(c.name),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 50,
                    height: 50,
                    child: BrandIcon(
                      c.icon,
                      color: active
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).brightness == Brightness.dark
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).colorScheme.primary,
                      size: 23,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              categoryLabel(context, c.name),
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.primary,
                fontSize: 12,
              ),
            ),
          ],
        );
      },
    ),
  );
}

void notice(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class VideoMedia extends StatefulWidget {
  const VideoMedia(this.path, {super.key, this.active = true});
  final bool active;
  final String path;
  @override
  State<VideoMedia> createState() => _VideoMediaState();
}

class _VideoMediaState extends State<VideoMedia> with WidgetsBindingObserver {
  VideoPlayerController? player;
  bool failed = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    final current = ++generation;
    final old = player;
    player = null;
    if (old != null) await old.dispose();
    if (!mounted || current != generation) return;
    setState(() => failed = false);
    try {
      final remote = widget.path.startsWith('local-media:');
      final source = remote
          ? await LocalMediaClient.shared.videoSource(widget.path.substring(12))
          : null;
      if (!mounted || current != generation) return;
      final p = source != null
          ? VideoPlayerController.networkUrl(
              source.url,
              httpHeaders: source.headers,
            )
          : VideoPlayerController.file(File(widget.path));
      player = p;
      p.addListener(() {
        if (mounted && current == generation && p.value.hasError && !failed) {
          setState(() => failed = true);
        }
      });
      // This bounds only startup, not the duration of playback/range requests.
      await p.initialize().timeout(const Duration(seconds: 45));
      if (!mounted || current != generation) return;
      setState(() {});
    } catch (_) {
      if (mounted && current == generation) setState(() => failed = true);
    }
  }

  @override
  void didUpdateWidget(covariant VideoMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      load();
    } else if (!widget.active) {
      player?.pause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) player?.pause();
  }

  @override
  void dispose() {
    generation++;
    WidgetsBinding.instance.removeObserver(this);
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ColoredBox(
      color: Theme.of(context).colorScheme.onSurface,
      child: failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.of(context).mediaVideoUnavailable,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                    TextButton(
                      onPressed: load,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: Text(AppLocalizations.of(context).retry),
                    ),
                  ],
                ),
              ),
            )
          : p == null || !p.value.isInitialized
          ? Center(child: CircularProgressIndicator(color: Colors.white))
          : Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: p.value.aspectRatio,
                  child: VideoPlayer(p),
                ),
                IconButton.filled(
                  tooltip: p.value.isPlaying ? 'Pause video' : 'Play video',
                  style: IconButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: .85),
                  ),
                  onPressed: () async {
                    p.value.isPlaying ? await p.pause() : await p.play();
                    if (mounted) setState(() {});
                  },
                  icon: BrandIcon(
                    p.value.isPlaying ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: VideoProgressIndicator(
                    p,
                    allowScrubbing: true,
                    colors: VideoProgressColors(
                      playedColor: Theme.of(context).colorScheme.surface,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class UserAvatar extends StatefulWidget {
  const UserAvatar(
    this.uid,
    this.name, {
    super.key,
    this.size = 42,
    this.onTap,
  });
  final Future<void> Function()? onTap;
  final String uid, name;
  final double size;
  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> stream;
  void connect() {
    stream = FirebaseFirestore.instance
        .collection('publicProfiles')
        .doc(widget.uid)
        .snapshots();
  }

  @override
  void initState() {
    super.initState();
    connect();
  }

  @override
  void didUpdateWidget(UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) connect();
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (_, snapshot) {
          final id = snapshot.data?.data()?['avatarId'] as String?;
          return Avatar(
            widget.name,
            onTap: widget.onTap,
            size: widget.size,
            photo: id == null ? '' : 'local-media:$id',
          );
        },
      );
}
