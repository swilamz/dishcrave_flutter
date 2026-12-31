import 'video_controls.dart';
import 'brand_icons.dart';
import 'l10n/app_localizations.dart';

import 'package:flutter/material.dart';

import 'social_models.dart';
import 'widgets.dart';
import 'remote_media_image.dart';

/// One carousel for composing, previewing and reading a multi-media post.
class MediaCarousel extends StatefulWidget {
  const MediaCarousel({
    super.key,
    required this.items,
    this.active = true,
    this.playVideos = true,
    this.inlineVideo = false,
    this.onOpenVideo,
    this.openViewer,
    this.onOpenPhoto,
    this.onRemove,
    this.initialPage = 0,
  });
  final List<PostMedia> items;
  final bool active, playVideos, inlineVideo;
  final int initialPage;
  final void Function(int, Widget)? openViewer;
  final ValueChanged<int>? onOpenVideo, onOpenPhoto;
  final ValueChanged<int>? onRemove;
  @override
  State<MediaCarousel> createState() => _MediaCarouselState();
}

class _MediaCarouselState extends State<MediaCarousel> {
  PageController? _controller;
  late int page = widget.initialPage;
  @override
  void didUpdateWidget(covariant MediaCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (page >= widget.items.length) {
      page = widget.items.isEmpty ? 0 : widget.items.length - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller?.hasClients == true) {
          _controller!.jumpToPage(page);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final extent = constraints.biggest.longestSide;
            final pixels = extent.isFinite
                ? extent * MediaQuery.devicePixelRatioOf(context)
                : 1000.0;
            // Buckets share decodes across small layout changes. The cap also
            // bounds decoded memory for the largest media slots.
            final decodeSize = mediaDecodeSize(pixels);
            Widget buildPage(BuildContext context, int i) {
              final item = widget.items[i];
              final fit = i == 0 ? BoxFit.cover : BoxFit.contain;
              final l = AppLocalizations.of(context);
              return Semantics(
                label: item.video
                    ? l.postVideoPosition(i + 1, widget.items.length)
                    : l.postPhotoPosition(i + 1, widget.items.length),
                child: !item.video
                    ? GestureDetector(
                        onTap: widget.onOpenPhoto == null
                            ? null
                            : () => widget.onOpenPhoto!(i),
                        child: FoodImage(
                          item.path,
                          decodeSize: decodeSize,
                          fit: fit,
                        ),
                      )
                    : widget.playVideos &&
                          i == page &&
                          (widget.active || widget.inlineVideo)
                    ? VideoMedia(
                        item.path,
                        key: ValueKey(item.path),
                        inline: widget.inlineVideo,
                        durationMs: item.durationMs,
                        openViewer: widget.openViewer == null
                            ? null
                            : (view) => widget.openViewer!(i, view),
                        fit: fit,
                        displayRatio: item.displayRatio,
                        active: widget.active,
                        onExpand: widget.onOpenVideo != null
                            ? () => widget.onOpenVideo!(i)
                            : null,
                      )
                    : ColoredBox(
                        color: Colors.black,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (item.path.startsWith('local-media:'))
                              VideoPoster(
                                item.path,
                                ratio: item.displayRatio,
                                fit: fit,
                              ),
                            if ((item.durationMs ?? 0) > 0)
                              PositionedDirectional(
                                end: 12,
                                bottom: 12,
                                child: VideoDurationBadge(item.durationMs!),
                              ),
                            Center(
                              child: IconButton(
                                tooltip: AppLocalizations.of(context).ui53,
                                onPressed: widget.onOpenVideo == null
                                    ? null
                                    : () => widget.onOpenVideo!(i),
                                icon: BrandIcon(
                                  Icons.play_circle_outline,
                                  color: Colors.white,
                                  size: 64,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              );
            }

            if (widget.items.length == 1) return buildPage(context, 0);
            return PageView.builder(
              controller: _controller ??= PageController(initialPage: page),
              itemCount: widget.items.length,
              onPageChanged: (i) => setState(() => page = i),
              itemBuilder: buildPage,
            );
          },
        ),
        if (widget.items.length > 1 || widget.onRemove != null)
          PositionedDirectional(
            start: 8,
            end: 12,
            top: widget.onRemove == null ? 12 : 6,
            child: Row(
              children: [
                if (widget.onRemove != null)
                  IconButton.filled(
                    tooltip: 'Remove media ${page + 1}',
                    onPressed: () => widget.onRemove!(page),
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                    icon: const BrandIcon(Icons.close, size: 20),
                  ),
                const Spacer(),
                if (widget.items.length > 1)
                  IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .72),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${page + 1}/${widget.items.length}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (widget.items.length > 1 && !widget.items[page].video)
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  widget.items.length,
                  (i) => Container(
                    width: i == page ? 18 : 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == page
                          ? Theme.of(context).colorScheme.surface
                          : Theme.of(context).colorScheme.surface
                                .withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 2),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ExpandedPostMedia extends StatelessWidget {
  const ExpandedPostMedia(this.item, {super.key, this.videoView});
  final Widget? videoView;
  final PostMedia item;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: item.video
        ? videoView ??
              VideoMedia(
                item.path,
                fullscreen: true,
                durationMs: item.durationMs,
                displayRatio: item.displayRatio,
                fit: BoxFit.contain,
              )
        : InteractiveViewer(
            maxScale: 5,
            child: FoodImage(item.path, fit: BoxFit.contain, decodeSize: 2400),
          ),
  );
}
