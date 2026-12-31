import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'l10n/app_localizations.dart';

String videoTime(Duration duration) {
  final seconds = duration.isNegative ? 0 : duration.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = seconds ~/ 60;
  return minutes < 60
      ? '$minutes:${two(seconds % 60)}'
      : '${minutes ~/ 60}:${two(minutes % 60)}:${two(seconds % 60)}';
}

class VideoDurationBadge extends StatelessWidget {
  const VideoDurationBadge(this.milliseconds, {super.key});
  final int milliseconds;
  @override
  Widget build(BuildContext context) {
    final time = videoTime(Duration(milliseconds: milliseconds));
    return Semantics(
      label: '${AppLocalizations.of(context).videoDuration} $time',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(time, textDirection: TextDirection.ltr, style: _clock),
        ),
      ),
    );
  }
}

const _clock = TextStyle(
  color: Colors.white,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  fontFeatures: [FontFeature.tabularFigures()],
);

class VideoControls extends StatefulWidget {
  const VideoControls({
    super.key,
    required this.controller,
    required this.fullscreen,
    required this.started,
    required this.toggle,
    required this.mute,
    required this.seek,
    this.expand,
  });
  final VideoPlayerController controller;
  final bool fullscreen, started;
  final VoidCallback toggle, mute;
  final VoidCallback? expand;
  final ValueChanged<Duration> seek;

  @override
  State<VideoControls> createState() => _VideoControlsState();
}

class _VideoControlsState extends State<VideoControls> {
  Timer? timer;
  bool shown = true;
  bool dragging = false;
  bool autoHide = false;
  bool get canHide {
    final v = widget.controller.value;
    return v.isPlaying && !v.isBuffering && !v.isCompleted && !dragging;
  }

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(VideoControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (canHide != autoHide) _restartTimer();
  }

  void _restartTimer() {
    timer?.cancel();
    autoHide = canHide;
    if (!autoHide) {
      shown = true;
      return;
    }
    timer = Timer(const Duration(seconds: 3), () {
      if (mounted && !MediaQuery.accessibleNavigationOf(context)) {
        setState(() => shown = false);
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final v = widget.controller.value;
    final ended = v.isCompleted;
    final playing = v.isPlaying && !ended;
    final muted = v.volume == 0;
    Widget button(String label, IconData icon, VoidCallback tap) => IconButton(
      tooltip: label,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        foregroundColor: Colors.white,
      ),
      onPressed: () {
        _restartTimer();
        tap();
      },
      icon: Icon(icon, size: 24),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => setState(() {
            shown = !shown;
            _restartTimer();
          }),
        ),
        if (!widget.started && !widget.fullscreen && v.duration > Duration.zero)
          PositionedDirectional(
            end: 12,
            top: 52,
            child: VideoDurationBadge(v.duration.inMilliseconds),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: IgnorePointer(
            ignoring: !shown,
            child: AnimatedOpacity(
              opacity: shown ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0xBD000000),
                      Color(0xDE000000),
                    ],
                    stops: [0, .5, 1],
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 22, 4, 4),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        button(
                          ended
                              ? l.videoReplay
                              : playing
                              ? l.pauseFeedVideo
                              : l.playFeedVideo,
                          ended
                              ? Icons.replay_rounded
                              : playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          widget.toggle,
                        ),
                        Expanded(
                          child: _Timeline(
                            controller: widget.controller,
                            fullscreen: widget.fullscreen,
                            started: widget.started,
                            seek: widget.seek,
                            onDrag: (active) {
                              dragging = active;
                              _restartTimer();
                            },
                          ),
                        ),
                        button(
                          muted ? l.videoUnmute : l.videoMute,
                          muted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          widget.mute,
                        ),
                        if (widget.expand case final expand?)
                          button(
                            widget.fullscreen ? l.videoExit : l.ui53,
                            widget.fullscreen
                                ? Icons.fullscreen_exit_rounded
                                : Icons.fullscreen_rounded,
                            expand,
                          ),
                      ],
                    ),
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

// Only the timeline listens to position ticks. The native texture stays mounted.
class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.controller,
    required this.fullscreen,
    required this.started,
    required this.seek,
    required this.onDrag,
  });
  final VideoPlayerController controller;
  final bool fullscreen, started;
  final ValueChanged<Duration> seek;
  final ValueChanged<bool> onDrag;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  double? drag;
  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<VideoPlayerValue>(
    valueListenable: widget.controller,
    builder: (context, v, _) {
      final max = v.duration.inMilliseconds.toDouble();
      final value =
          drag ?? v.position.inMilliseconds.toDouble().clamp(0.0, max);
      final pos = Duration(milliseconds: value.round());
      final l = AppLocalizations.of(context);
      final label = widget.fullscreen
          ? '${videoTime(pos)} / ${videoTime(v.duration)}'
          : drag != null || !widget.started
          ? videoTime(pos)
          : '−${videoTime(v.duration - pos)}';
      final time = Text(
        label,
        style: _clock,
        maxLines: 1,
        semanticsLabel: widget.fullscreen || drag != null || !widget.started
            ? label
            : '${l.videoRemaining} $label',
      );
      final track = Semantics(
        label: l.videoSeek,
        child: SizedBox(
          height: 48,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value,
              max: max,
              activeColor: Colors.white,
              inactiveColor: Colors.white38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              semanticFormatterCallback: (ms) =>
                  videoTime(Duration(milliseconds: ms.round())),
              onChangeStart: (ms) {
                widget.onDrag(true);
                setState(() => drag = ms);
              },
              onChanged: (ms) {
                if (drag == null) {
                  widget.seek(Duration(milliseconds: ms.round()));
                } else {
                  setState(() => drag = ms);
                }
              },
              onChangeEnd: (ms) {
                widget.seek(Duration(milliseconds: ms.round()));
                setState(() => drag = null);
                widget.onDrag(false);
              },
            ),
          ),
        ),
      );
      return LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth <
              85 +
                  MediaQuery.textScalerOf(context)
                      .scale(widget.fullscreen ? 100 : 48)) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: time),
                track,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: track),
              time,
            ],
          );
        },
      );
    },
  );
}
