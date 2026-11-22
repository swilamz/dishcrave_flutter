import 'package:flutter/material.dart';

import 'l10n/app_localizations.dart';
import 'remote_media_image.dart';
import 'dish_plate_icon.dart';

/// Original artwork-free cover when business photography cannot be reused.
/// It identifies the listing without pretending to be a photograph or logo.
class RestaurantCoverPlaceholder extends StatelessWidget {
  const RestaurantCoverPlaceholder({
    super.key,
    required this.name,
    required this.category,
  });
  final String name, category;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            DishPlateIcon(size: 36, color: scheme.tertiary),
          ],
        ),
      ),
    );
  }
}

typedef RestaurantImageBuilder = Widget Function(
  String id,
  BoxFit fit,
  int? decodeWidth,
);

/// Shares authenticated media loading with the feed. Only the open page decodes
/// its source image at full resolution; gallery thumbnails remain downsampled.
Widget restaurantImage(
  BuildContext context,
  String id,
  BoxFit fit,
  int? decodeWidth, {
  bool thumbnail = false,
  Widget Function(VoidCallback retry)? errorBuilder,
}) {
  final scheme = Theme.of(context).colorScheme;
  if (id.isEmpty) {
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        Icons.storefront_outlined,
        size: 32,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
  return RemoteMediaImage(
    id,
    fit: fit,
    decodeWidth: decodeWidth,
    thumbnail: thumbnail,
    errorBuilder:
        errorBuilder ??
        (retry) => ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(
            child: IconButton(
              onPressed: retry,
              tooltip: AppLocalizations.of(context).retry,
              icon: Icon(Icons.refresh, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
  );
}

class RestaurantMediaViewer extends StatefulWidget {
  const RestaurantMediaViewer({
    super.key,
    required this.ids,
    required this.title,
    this.initialPage = 0,
    this.imageBuilder,
  });
  final List<String> ids;
  final String title;
  final int initialPage;
  final RestaurantImageBuilder? imageBuilder;
  @override
  State<RestaurantMediaViewer> createState() => _RestaurantMediaViewerState();
}

class _RestaurantMediaViewerState extends State<RestaurantMediaViewer> {
  late final PageController pages = PageController(
    initialPage: widget.initialPage,
  );
  late int page = widget.initialPage;
  bool zoomed = false;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: l.rpClose,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: Center(child: Text(l.rpPage(page + 1, widget.ids.length))),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                l.rpZoom,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: PageView.builder(
                  controller: pages,
                  itemCount: widget.ids.length,
                  physics: zoomed ? const NeverScrollableScrollPhysics() : null,
                  onPageChanged: (value) => setState(() {
                    page = value;
                    zoomed = false;
                  }),
                  itemBuilder: (context, index) => _ZoomImage(
                    key: ValueKey('${widget.ids[index]}-$index'),
                    active: index == page,
                    onZoom: (value) {
                      if (index == page && value != zoomed) {
                        setState(() => zoomed = value);
                      }
                    },
                    child:
                        (widget.imageBuilder ??
                        (id, fit, width) => restaurantImage(
                          context,
                          id,
                          fit,
                          width,
                        ))(widget.ids[index], BoxFit.contain, null),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomImage extends StatefulWidget {
  const _ZoomImage({
    super.key,
    required this.child,
    required this.active,
    required this.onZoom,
  });
  final Widget child;
  final bool active;
  final ValueChanged<bool> onZoom;
  @override
  State<_ZoomImage> createState() => _ZoomImageState();
}

class _ZoomImageState extends State<_ZoomImage> {
  final transform = TransformationController();
  @override
  void initState() {
    super.initState();
    transform.addListener(changed);
  }

  void changed() => widget.onZoom(transform.value.getMaxScaleOnAxis() > 1.01);
  @override
  void didUpdateWidget(_ZoomImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      transform.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    transform.removeListener(changed);
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: transform,
    minScale: 1,
    maxScale: 5,
    child: SizedBox.expand(child: widget.child),
  );
}
