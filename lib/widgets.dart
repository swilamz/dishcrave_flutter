import 'dish_plate_icon.dart';
import 'l10n/app_localizations.dart';
import 'brand_icons.dart';
import 'clickable_avatar.dart';
import 'interface_labels.dart';

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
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
  const FoodImage(
    this.path, {
    super.key,
    this.fit = BoxFit.cover,
    this.decodeSize = 1000,
  });
  final String path;
  final BoxFit fit;
  final int decodeSize;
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
      // The server's small derivative is suitable for grids and avatars.
      return RemoteMediaImage(
        path.substring(12),
        fit: fit,
        decodeWidth: decodeSize,
        thumbnail: decodeSize <= 480,
      );
    }
    final ImageProvider source = path.startsWith('assets/')
        ? AssetImage(path)
        : FileImage(File(path));
    return Image(
      image: ResizeImage(
        source,
        width: decodeSize,
        height: decodeSize,
        policy: ResizeImagePolicy.fit,
      ),
      fit: fit,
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
                decodeWidth: _avatarDecodeSize(context),
                fallback: Avatar(name, size: size),
              )
            : FoodImage(photo, decodeSize: _avatarDecodeSize(context)),
      ),
    );
    return onTap == null
        ? image
        : ClickableAvatar(label: name, onTap: onTap!, child: image);
  }

  int _avatarDecodeSize(BuildContext context) =>
      (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 480);
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.title, this.subtitle, {super.key, this.icon});
  final String title, subtitle;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
        if (action != null)
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              widthFactor: 1,
              child: TextButton(
                onPressed: onTap,
                child: Text(action!, textAlign: TextAlign.center),
              ),
            ),
          ),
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 88 + (MediaQuery.textScalerOf(context).scale(12) - 12) * 1.8,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: foodCategories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemBuilder: (context, i) {
          final c = foodCategories[i];
          final active = selected == c.name;
          final label = categoryLabel(context, c.name);
          return Semantics(
            selected: active,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => onSelect(c.name),
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    Ink(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? scheme.tertiary : Colors.transparent,
                      ),
                      child: Center(
                        child: BrandIcon(
                          c.icon,
                          color: active
                              ? scheme.onTertiary
                              : dark
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                          size: 23,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      label,
                      style: TextStyle(
                        color: dark ? scheme.onSurface : scheme.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

void notice(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Both poster and player use the same centered source rectangle, including
/// when a scaled thumbnail has rounded to the nearest whole pixel.
class VideoFrame extends StatelessWidget {
  const VideoFrame({
    super.key,
    required this.ratio,
    required this.fit,
    required this.child,
  });
  final double ratio;
  final BoxFit fit;
  final Widget child;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: fit,
    clipBehavior: Clip.hardEdge,
    child: SizedBox(width: 480 * ratio, height: 480, child: child),
  );
}

class VideoPoster extends StatelessWidget {
  const VideoPoster(
    this.path, {
    super.key,
    required this.ratio,
    required this.fit,
  });
  final String path;
  final double? ratio;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final poster = RemoteMediaImage(
      path.substring(12),
      thumbnail: true,
      decodeWidth: 480,
      fit: ratio == null ? fit : BoxFit.cover,
      fallback: const ColoredBox(color: Colors.black),
    );
    return ratio == null
        ? poster
        : VideoFrame(ratio: ratio!, fit: fit, child: poster);
  }
}

class VideoMedia extends StatefulWidget {
  const VideoMedia(
    this.path, {
    super.key,
    this.active = true,
    this.inline = false,
    this.onExpand,
    this.fit = BoxFit.contain,
    this.displayRatio,
    this.mediaClient,
  });
  final LocalMediaClient? mediaClient;
  final bool inline;
  final VoidCallback? onExpand;
  final BoxFit fit;
  final double? displayRatio;
  final bool active;
  final String path;
  @override
  State<VideoMedia> createState() => _VideoMediaState();
}

class _VideoMediaState extends State<VideoMedia> with WidgetsBindingObserver {
  VideoPlayerController? player;
  bool failed = false;
  bool _loading = false;
  bool _visible = false;
  bool _playing = false;
  // Give audio focus to the last feed video explicitly played.
  static _VideoMediaState? _playingInline;
  Timer? _warmup;
  Timer? _recovery;
  bool _retried = false;
  String? _owner;
  int? _session;
  LocalMediaClient get _media => widget.mediaClient ?? LocalMediaClient.shared;
  bool get _sameSession =>
      _owner != null &&
      _owner == _media.userId &&
      _session == _media.mediaSessionVersion;
  bool _playRequested = false;
  bool _started = false;
  bool _buffering = false;
  bool _routeCurrent = true;
  bool _visibilityCheckScheduled = false;
  int _generation = 0;
  AppLifecycleState? _lifecycle;
  Set<ScrollPosition> _positions = {};

  @override
  void initState() {
    super.initState();
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    final positions = {
      if (Scrollable.maybeOf(context, axis: Axis.vertical) case final scroll?)
        scroll.position,
      if (Scrollable.maybeOf(context, axis: Axis.horizontal) case final scroll?)
        scroll.position,
    };
    for (final position in _positions.difference(positions)) {
      position.removeListener(_scheduleVisibilityCheck);
      position.isScrollingNotifier.removeListener(_scheduleVisibilityCheck);
    }
    for (final position in positions.difference(_positions)) {
      position.addListener(_scheduleVisibilityCheck);
      position.isScrollingNotifier.addListener(_scheduleVisibilityCheck);
    }
    _positions = positions;
    _scheduleVisibilityCheck();
  }

  @override
  void didUpdateWidget(covariant VideoMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.mediaClient != widget.mediaClient ||
        (oldWidget.active && !widget.active)) {
      _visible = false;
      _releasePlayer();
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state != AppLifecycleState.resumed) {
      _visible = false;
      _pauseWhenHidden();
    }
    _scheduleVisibilityCheck();
  }

  @override
  void didHaveMemoryPressure() {
    if (!_visible && (player != null || _loading)) {
      setState(_releasePlayer);
    }
  }

  void _scheduleVisibilityCheck() {
    if (_visibilityCheckScheduled) return;
    _visibilityCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (!mounted) return;
      _visible =
          widget.active &&
          _routeCurrent &&
          (_lifecycle == null || _lifecycle == AppLifecycleState.resumed) &&
          _intersectsViewports();
      if (!_visible) {
        _pauseWhenHidden();
      } else if (player == null && !_loading && !failed) {
        if (widget.inline) {
          // Starting a native decoder while reversing through the feed can
          // stall scrolling. Explicit play taps still start immediately.
          if (_positions.any((p) => p.isScrollingNotifier.value)) {
            _warmup?.cancel();
            _warmup = null;
            return;
          }
          _warmup ??= Timer(const Duration(milliseconds: 280), () {
            _warmup = null;
            if (mounted &&
                _visible &&
                !_positions.any((p) => p.isScrollingNotifier.value)) {
              unawaited(load());
            }
          });
        } else {
          unawaited(load());
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _intersectsViewports() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    // A selected carousel page can still be clipped by its vertical scroll
    // view or the outer tab pager. Check each viewport after layout.
    var bounds = MatrixUtils.transformRect(
      box.getTransformTo(null),
      box.paintBounds,
    );
    if (!bounds.isFinite || bounds.isEmpty) return false;
    var viewport = RenderAbstractViewport.maybeOf(box.parent);
    while (viewport != null) {
      bounds = bounds.intersect(
        MatrixUtils.transformRect(
          viewport.getTransformTo(null),
          viewport.paintBounds,
        ),
      );
      if (!bounds.isFinite || bounds.isEmpty) return false;
      viewport = RenderAbstractViewport.maybeOf(viewport.parent);
    }
    return true;
  }

  Future<void> load({bool refresh = false}) async {
    if (!_visible || _loading || player != null) return;
    _warmup?.cancel();
    _warmup = null;
    _recovery?.cancel();
    _recovery = null;
    final generation = ++_generation;
    setState(() {
      failed = false;
      _loading = true;
    });
    final measurement = developer.TimelineTask()
      ..start('media.video.initialize');
    var initialized = false;
    try {
      final remote = widget.path.startsWith('local-media:');
      final pending = remote
          ? _media.videoSource(widget.path.substring(12), refresh: refresh)
          : null;
      if (remote) {
        _owner = _media.userId;
        _session = _media.mediaSessionVersion;
      }
      final source = await pending;
      if (!mounted || generation != _generation || !_visible) return;
      // Own playback policy here so the plugin cannot resume an offscreen
      // controller after the app returns to the foreground.
      final options = VideoPlayerOptions(allowBackgroundPlayback: true);
      final p = source != null
          ? VideoPlayerController.networkUrl(
              source.url,
              httpHeaders: source.headers,
              videoPlayerOptions: options,
            )
          : VideoPlayerController.file(
              File(widget.path),
              videoPlayerOptions: options,
            );
      player = p;
      p.addListener(() => _playerChanged(p, generation));
      // Bounds startup, not the time spent playing or seeking.
      await p.initialize().timeout(const Duration(seconds: 45));
      if (remote && !_sameSession) {
        if (mounted && generation == _generation) _showPlaybackFailure();
        return;
      }
      initialized = true;
      if (mounted && generation == _generation && _visible && _playRequested) {
        _playRequested = false;
        await _setPlaying(p, true);
      }
    } catch (_) {
      if (mounted && generation == _generation) _showPlaybackFailure();
    } finally {
      measurement.finish(arguments: {'initialized': initialized});
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _playerChanged(VideoPlayerController p, int generation) {
    if (!mounted || generation != _generation || p != player) return;
    if (p.value.hasError && !_loading) {
      _showPlaybackFailure();
    } else if (p.value.isPlaying != _playing ||
        p.value.isBuffering != _buffering) {
      setState(() {
        _playing = p.value.isPlaying;
        _buffering = p.value.isBuffering;
        if (_playing) _started = true;
      });
      if (!_visible) _pauseWhenHidden();
    }
  }

  Future<void> _setPlaying(VideoPlayerController p, bool playing) async {
    if (p != player || (playing && !_visible)) return;
    try {
      if (playing) {
        if (widget.inline) _claimPlayback();
        await p.play();
      } else {
        await p.pause();
      }
    } catch (_) {
      if (mounted && p == player) _showPlaybackFailure();
    }
  }

  void _claimPlayback() {
    final other = _playingInline;
    _playingInline = this;
    if (other == null || other == this) return;
    // Cancel a queued first tap too, so a slow initializer can't steal focus.
    other._pausePlayback();
  }

  void _pauseWhenHidden() {
    if (_recovery != null) {
      setState(_releasePlayer);
      return;
    }
    _warmup?.cancel();
    _warmup = null;
    _pausePlayback();
  }

  void _pausePlayback() {
    if (_playRequested) setState(() => _playRequested = false);
    final p = player;
    if (p != null && p.value.isPlaying) unawaited(_setPlaying(p, false));
  }

  void _showPlaybackFailure() {
    // Native players can hide the HTTP status. Reopen the same media once
    // with a fresh ID token. A denied second request stays denied.
    final recover =
        widget.path.startsWith('local-media:') &&
        _visible &&
        !_retried &&
        _sameSession;
    final resume = _playRequested || _playing;
    setState(() {
      _releasePlayer();
      failed = !recover;
      if (!recover) return;
      _retried = true;
      _loading = true;
      _playRequested = resume;
      if (resume && widget.inline) _playingInline = this;
      _recovery = Timer(const Duration(milliseconds: 650), () {
        _recovery = null;
        if (!mounted) return;
        if (!_visible || !_sameSession) {
          setState(() {
            _releasePlayer();
            failed = true;
          });
          return;
        }
        _loading = false;
        unawaited(load(refresh: true));
      });
    });
  }

  void _releasePlayer() {
    _recovery?.cancel();
    _recovery = null;
    _retried = false;
    if (_playingInline == this) _playingInline = null;
    _warmup?.cancel();
    _warmup = null;
    _playRequested = _started = _buffering = false;
    _generation++;
    final old = player;
    player = null;
    _playing = false;
    _loading = false;
    failed = false;
    if (old != null) unawaited(old.dispose().catchError((Object _) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final position in _positions) {
      position.removeListener(_scheduleVisibilityCheck);
      position.isScrollingNotifier.removeListener(_scheduleVisibilityCheck);
    }
    _releasePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleVisibilityCheck();
    final p = player;
    final l = AppLocalizations.of(context);
    final ready = p != null && p.value.isInitialized && !_loading;
    return ColoredBox(
      color: Colors.black,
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
                      onPressed: () {
                        _retried = true;
                        unawaited(load(refresh: true));
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: Text(AppLocalizations.of(context).retry),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              alignment: Alignment.center,
              children: [
                // Reserve the entire media slot even before native startup.
                const SizedBox.expand(),
                if (ready)
                  Positioned.fill(
                    child: VideoFrame(
                      ratio: widget.displayRatio ?? p.value.aspectRatio,
                      fit: widget.fit,
                      child: VideoPlayer(p),
                    ),
                  ),
                if (widget.inline &&
                    !_started &&
                    widget.path.startsWith('local-media:'))
                  Positioned.fill(
                    child: VideoPoster(
                      widget.path,
                      ratio: widget.displayRatio,
                      fit: widget.fit,
                    ),
                  ),
                if (widget.active && widget.onExpand != null)
                  PositionedDirectional(
                    end: 8,
                    bottom: 44,
                    child: IconButton.filled(
                      tooltip: l.ui53,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                      ),
                      onPressed: widget.onExpand,
                      icon: const Icon(
                        Icons.open_in_full_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                if (_playRequested ||
                    (!ready && !widget.inline) ||
                    (_buffering && _playing))
                  const SizedBox.square(
                    dimension: 56,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                if (widget.active && (ready || widget.inline))
                  IconButton.filled(
                    tooltip: _playing || _playRequested
                        ? l.pauseFeedVideo
                        : l.playFeedVideo,
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary
                          .withValues(alpha: .9),
                    ),
                    onPressed: () {
                      if (!_visible) return;
                      if (ready) {
                        unawaited(_setPlaying(p, !p.value.isPlaying));
                      } else {
                        setState(() => _playRequested = !_playRequested);
                        if (_playRequested) {
                          _claimPlayback();
                          unawaited(load());
                        }
                      }
                    },
                    icon: BrandIcon(
                      _playing || _playRequested
                          ? Icons.pause
                          : Icons.play_arrow,
                      color: Colors.white,
                    ),
                  ),
                if (ready)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: widget.inline ? 16 : 12,
                    child: VideoProgressIndicator(
                      p,
                      allowScrubbing: true,
                      colors: VideoProgressColors(playedColor: Colors.white),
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
