import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'data.dart';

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
    colorFilter: const ColorFilter.mode(teal, BlendMode.srcIn),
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
    Widget failure(BuildContext c, Object e, StackTrace? s) => const ColoredBox(
      color: soft,
      child: Center(child: Icon(Icons.broken_image_outlined, color: muted)),
    );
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
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: teal.withValues(alpha: .18), width: 1.5),
      ),
      padding: const EdgeInsets.all(3),
      child: ClipOval(
        child: photo.isEmpty
            ? ColoredBox(
                color: teal,
                child: Center(
                  child: Text(
                    name.isEmpty ? 'D' : name[0].toUpperCase(),
                    style: TextStyle(
                      color: cream,
                      fontSize: size * .4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : FoodImage(photo),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.title,
    this.subtitle, {
    super.key,
    this.icon = Icons.auto_awesome_outlined,
  });
  final String title, subtitle;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
    child: Column(
      children: [
        Icon(icon, size: 34, color: teal),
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
          style: const TextStyle(color: muted, height: 1.5),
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
    padding: const EdgeInsets.fromLTRB(22, 24, 22, 12),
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
    height: 88,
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
              label: '${c.name} category',
              selected: active,
              button: true,
              child: Material(
                color: active ? teal : soft,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelect(c.name),
                  customBorder: const CircleBorder(),
                  child: SizedBox(
                    width: 50,
                    height: 50,
                    child: Icon(c.icon, color: active ? cream : teal, size: 23),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(c.name, style: const TextStyle(color: teal, fontSize: 12)),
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
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    try {
      final p = VideoPlayerController.file(File(widget.path));
      player = p;
      await p.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'This video could not be opened. Choose another file.',
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant VideoMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      player?.pause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) player?.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ColoredBox(
      color: ink,
      child: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error!, style: const TextStyle(color: cream)),
              ),
            )
          : p == null || !p.value.isInitialized
          ? const Center(child: CircularProgressIndicator(color: cream))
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
                    backgroundColor: teal.withValues(alpha: .85),
                  ),
                  onPressed: () async {
                    p.value.isPlaying ? await p.pause() : await p.play();
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    p.value.isPlaying ? Icons.pause : Icons.play_arrow,
                    color: cream,
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: VideoProgressIndicator(
                    p,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(playedColor: cream),
                  ),
                ),
              ],
            ),
    );
  }
}
