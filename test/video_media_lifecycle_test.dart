import 'dart:async';

import 'package:dishcrave_flutter/video_controls.dart';

import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/widgets.dart';
import 'package:dishcrave_flutter/local_media_client.dart';
import 'package:dishcrave_flutter/media_carousel.dart';
import 'package:dishcrave_flutter/social_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// Use the video plugin's existing platform interface to exercise the real
// controller and observe native calls without starting a device player.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

void main() {
  late _VideoPlatform platform;
  late VideoPlayerPlatform previous;

  setUp(() {
    previous = VideoPlayerPlatform.instance;
    VideoPlayerPlatform.instance = platform = _VideoPlatform();
  });

  tearDown(() {
    VideoPlayerPlatform.instance = previous;
  });

  test('video clock uses minutes or hours without wrapping', () {
    expect(videoTime(Duration.zero), '0:00');
    expect(videoTime(const Duration(seconds: 65)), '1:05');
    expect(videoTime(const Duration(seconds: 3662)), '1:01:02');
    expect(videoTime(const Duration(seconds: -1)), '0:00');
  });

  testWidgets(
    'one native player seeks and returns from full screen, fades and replays',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const item = PostMedia('local.mp4', video: true, durationMs: 10000);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 340,
            height: 195,
            child: MediaCarousel(
              inlineVideo: true,
              items: const [item],
              openViewer: (_, view) {
                nav.currentState!.push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: ExpandedPostMedia(item, videoView: view),
                    ),
                  ),
                );
              },
            ),
          ),
          navigator: nav,
        ),
      );
      expect(find.text('0:10'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      for (final label in ['Play video', 'Mute video', 'Open video']) {
        final rect = tester.getSize(find.byTooltip(label));
        expect(rect.shortestSide, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      expect(find.text('−0:10'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byTooltip('Pause video').hitTestable(), findsNothing);
      await tester.tap(find.byType(VideoControls));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pause video').hitTestable(), findsOneWidget);
      final slider = find.byType(Slider);
      expect(tester.getSize(slider).height, greaterThanOrEqualTo(48));
      final finger = await tester.startGesture(tester.getCenter(slider));
      await tester.pump();
      expect(find.text('0:05'), findsOneWidget);
      await finger.up();
      await tester.pump();
      expect(platform.position.inMilliseconds, closeTo(5000, 10));
      await tester.tap(find.byTooltip('Open video'));
      await tester.pumpAndSettle();
      expect(find.text('0:05 / 0:10'), findsOneWidget);
      final pauses = platform.paused;
      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pumpAndSettle();
      expect(platform.paused, pauses);
      expect(find.byTooltip('Pause video'), findsOneWidget);
      await tester.tap(find.byTooltip('Open video'));
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      expect(find.byTooltip('Pause video'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause video'));
      await tester.pump();
      await tester.tapAt(tester.getCenter(slider) + const Offset(100, 0));
      await tester.pump();
      final returned = platform.position;
      expect(returned.inMilliseconds, greaterThan(5000));
      await tester.tap(find.byTooltip('Exit full screen'));
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      expect(
        find.text('−${videoTime(const Duration(seconds: 10) - returned)}'),
        findsOneWidget,
      );
      platform._events[0]!.add(VideoEvent(eventType: VideoEventType.completed));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Replay video'));
      await tester.pump();
      expect(platform.position, Duration.zero);
      expect(find.byTooltip('Pause video'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(platform.disposed, 1);
    },
  );

  testWidgets(
    'Arabic controls keep left-to-right seeking and mute survives feed replacement',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      Future<void> show(String file) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 280,
                height: 160,
                child: VideoMedia(file, inline: true, onExpand: () {}),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      }

      await show('a.mp4');
      expect(
        Directionality.of(tester.element(find.byType(Slider))),
        TextDirection.ltr,
      );
      await tester.tap(find.byTooltip('كتم صوت الفيديو'));
      await tester.pump();
      await show('b.mp4');
      expect(platform.volume, 0);
      await tester.tap(find.byTooltip('تشغيل صوت الفيديو'));
      await tester.pump();
      expect(platform.volume, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'mixed carousel keeps the first crop and contains a rotated second video',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      int? expanded;
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 320,
            height: 180,
            child: MediaCarousel(
              items: const [
                PostMedia('assets/food/pasta.jpg', width: 16, height: 9),
                PostMedia('rotated.mp4', video: true, width: 9, height: 16),
              ],
              onOpenVideo: (i) => expanded = i,
            ),
          ),
        ),
      );
      await tester.drag(find.byType(PageView), const Offset(-310, 0));
      await tester.pumpAndSettle();
      final frame = tester.widget<VideoFrame>(find.byType(VideoFrame));
      expect(frame.ratio, 9 / 16);
      expect(frame.fit, BoxFit.contain);
      expect(tester.getSize(find.byType(MediaCarousel)), const Size(320, 180));
      await tester.tap(find.byTooltip('Open video'));
      expect(expanded, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'first portrait video uses a stable cover crop and expansion shows the full frame',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      const item = PostMedia('rotated.mp4', video: true, width: 9, height: 16);
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 320,
            height: 400,
            child: MediaCarousel(
              playVideos: false,
              items: [
                PostMedia(
                  'local-media:poster',
                  video: true,
                  width: 9,
                  height: 16,
                ),
              ],
            ),
          ),
        ),
      );
      final poster = tester.widget<VideoFrame>(find.byType(VideoFrame));
      final posterRect = tester.getRect(find.byType(VideoFrame));

      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 320,
            height: 400,
            child: MediaCarousel(items: [item], inlineVideo: true),
          ),
        ),
      );
      final before = tester.getSize(find.byType(VideoMedia));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(VideoMedia)), before);
      final frame = tester.widget<VideoFrame>(find.byType(VideoFrame));
      expect(frame.fit, poster.fit);
      expect(frame.ratio, poster.ratio);
      expect(tester.getRect(find.byType(VideoFrame)), posterRect);
      expect(frame.fit, BoxFit.cover);
      expect(frame.ratio, 9 / 16);
      await tester.pumpWidget(_app(const ExpandedPostMedia(item)));
      await tester.pumpAndSettle();
      final expanded = tester.widget<VideoFrame>(find.byType(VideoFrame));
      expect(expanded.fit, BoxFit.contain);
      expect(expanded.ratio, 9 / 16);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'inline video warms silently, skips flings and plays on first tap',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      Widget preview(String id) =>
          _app(SizedBox(height: 240, child: VideoMedia(id, inline: true)));
      await tester.pumpWidget(preview('skip.mp4'));
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pumpWidget(preview('watch.mp4'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(platform.created, 0);
      await tester.pump(const Duration(milliseconds: 90));
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      expect(platform.played, 0);
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      expect(platform.played, 1);
      await tester.pumpWidget(preview('early.mp4'));
      await tester.tap(find.byTooltip('Play video'));
      await tester.pumpAndSettle();
      expect(platform.played, 2);
      expect(platform.created, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(platform.disposed, 2);
    },
  );

  testWidgets(
    'reverse scrolling defers native video startup until the feed settles',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final scroll = ScrollController(initialScrollOffset: 240);
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _app(
          ListView(
            controller: scroll,
            children: const [
              SizedBox(height: 300),
              SizedBox(
                height: 350,
                child: VideoMedia('return.mp4', inline: true),
              ),
              SizedBox(height: 900),
            ],
          ),
        ),
      );
      final drag = await tester.startGesture(const Offset(150, 200));
      await drag.moveBy(const Offset(0, 65));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(platform.created, 0);
      await drag.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      expect(platform.played, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'switching feed tabs releases inline video and prevents automatic resume',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      int? opened;
      Widget feed(bool active) => _app(
        SizedBox(
          height: 260,
          child: MediaCarousel(
            items: const [PostMedia('visit.mp4', video: true)],
            inlineVideo: true,
            active: active,
            onOpenVideo: (i) => opened = i,
          ),
        ),
      );
      await tester.pumpWidget(feed(true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      await tester.tap(find.byTooltip('Open video'));
      expect(opened, 0);
      await tester.pumpWidget(feed(false));
      await tester.pumpAndSettle();
      expect(platform.disposed, 1);
      await tester.pumpWidget(feed(true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(platform.created, 2);
      expect(platform.played, 1);
      expect(find.byTooltip('Play video'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(platform.disposed, 2);
    },
  );

  testWidgets('only one visible feed video plays and loading keeps its width', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      _app(
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 200, child: VideoMedia('a.mp4', inline: true)),
            SizedBox(height: 200, child: VideoMedia('b.mp4', inline: true)),
          ],
        ),
      ),
    );
    final before = tester.getSize(find.byType(VideoMedia).first);
    expect(before.width, tester.getSize(find.byType(Scaffold)).width);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(VideoMedia).first), before);
    await tester.tap(find.byTooltip('Play video').first);
    await tester.pump();
    final paused = platform.paused;
    await tester.tap(find.byTooltip('Play video').last);
    await tester.pump();
    expect(platform.paused, paused + 1);
    expect(platform.played, 2);
    expect(find.byTooltip('Pause video'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  for (final outcome in ['recover', 'offline', 'signout', 'hidden']) {
    testWidgets(
      'remote video refreshes once and respects visibility and account: $outcome',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final client = LocalMediaClient(
          baseUrl: 'https://media.example.test',
          userId: () => 'owner',
          token: () async => 'old',
          refreshToken: () async => 'fresh',
        );
        Widget view(bool active) => _app(
          SizedBox(
            height: 240,
            child: VideoMedia(
              'local-media:stable-id',
              mediaClient: client,
              active: active,
            ),
          ),
        );
        platform.failInitialization = true;
        await tester.pumpWidget(view(true));
        await tester.pump();
        expect(platform.created, 1);
        expect(platform.disposed, 1);
        if (outcome == 'recover') platform.failInitialization = false;
        if (outcome == 'signout') client.clearSession();
        if (outcome == 'hidden') await tester.pumpWidget(view(false));
        await tester.pump(const Duration(milliseconds: 700));
        if (outcome != "hidden") await tester.pumpAndSettle();
        if (outcome == 'hidden' || outcome == 'signout') {
          expect(platform.created, 1);
        } else {
          expect(platform.auth, ['Bearer old', 'Bearer fresh']);
          if (outcome == 'recover') {
            expect(find.byTooltip('Play video'), findsOneWidget);
          } else {
            await tester.pump(const Duration(seconds: 5));
            expect(platform.created, 2);
            expect(find.byType(TextButton), findsOneWidget);
            platform.failInitialization = false;
            await tester.tap(find.byType(TextButton));
            await tester.pumpAndSettle();
            expect(platform.auth.last, 'Bearer fresh');
            expect(find.byTooltip('Play video'), findsOneWidget);
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(platform.disposed, platform.created);
      },
    );
  }

  testWidgets(
    'a stream interrupted during playback restarts once with fresh authorization',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final client = LocalMediaClient(
        baseUrl: 'https://media.example.test',
        userId: () => 'owner',
        token: () async => 'old',
        refreshToken: () async => 'new',
      );
      await tester.pumpWidget(
        _app(
          SizedBox(
            height: 240,
            child: VideoMedia('local-media:stream', mediaClient: client),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      expect(platform.played, 1);
      platform._events[0]!.addError(
        PlatformException(code: 'Offline', message: 'Connection lost'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(platform.auth, ['Bearer old', 'Bearer new']);
      expect(platform.played, 2);
      platform._events[1]!.addError(
        PlatformException(code: 'Offline', message: 'Connection lost'),
      );
      await tester.pumpAndSettle();
      expect(platform.created, 2);
      expect(find.byType(TextButton), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('video startup errors release a player and can be retried', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    platform.failInitialization = true;
    await tester.pumpWidget(
      _app(const SizedBox(height: 240, child: VideoMedia('test.mp4'))),
    );
    await tester.pumpAndSettle();
    expect(platform.created, 1);
    expect(platform.disposed, 1);
    expect(find.byType(TextButton), findsOneWidget);

    platform.failInitialization = false;
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(platform.created, 2);
    expect(find.byTooltip('Play video'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(platform.disposed, 2);
  });

  testWidgets(
    'video starts only while visible and pauses outside the viewport',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            controller: scroll,
            child: const Column(
              children: [
                SizedBox(height: 750),
                SizedBox(height: 240, child: VideoMedia('test.mp4')),
                SizedBox(height: 750),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(platform.created, 0);

      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      expect(platform.played, 1);

      final pausesBeforeScroll = platform.paused;
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(platform.paused, pausesBeforeScroll + 1);

      scroll.jumpTo(500);
      await tester.pumpAndSettle();
      expect(platform.created, 1);
      expect(platform.played, 1);
      expect(find.byTooltip('Play video'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(find.byType(VideoMedia, skipOffstage: false), findsNothing);
      expect(platform.disposed, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'video remains paused after a covered route or app backgrounding',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        _app(
          const SizedBox(height: 240, child: VideoMedia('test.mp4')),
          navigator: navigator,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();

      final beforeRoute = platform.paused;
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(platform.paused, beforeRoute + 1);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(platform.played, 1);

      await tester.tap(find.byTooltip('Play video'));
      await tester.pump();
      final beforeBackground = platform.paused;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(platform.paused, beforeBackground + 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(platform.played, 2);
      expect(find.byTooltip('Play video'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}

Widget _app(Widget body, {GlobalKey<NavigatorState>? navigator}) => MaterialApp(
  navigatorKey: navigator,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

class _VideoPlatform extends VideoPlayerPlatform {
  int created = 0, paused = 0, played = 0, disposed = 0;
  bool failInitialization = false;
  final auth = <String?>[];
  final _events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    auth.add(options.dataSource.httpHeaders['Authorization']);
    final id = created++;
    final events = StreamController<VideoEvent>(onCancel: () async {});
    _events[id] = events;
    if (failInitialization) {
      events.addError(PlatformException(code: 'Offline', message: 'No video'));
    } else {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 10),
          size: const Size(160, 90),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {
    this.volume = volume;
  }

  double volume = 1;
  Duration position = Duration.zero;
  @override
  Future<void> seekTo(int playerId, Duration position) async {
    this.position = position;
  }

  @override
  Future<void> play(int playerId) async {
    played++;
  }

  @override
  Future<void> pause(int playerId) async {
    paused++;
  }

  @override
  Future<void> dispose(int playerId) async {
    disposed++;
    await _events.remove(playerId)?.close();
  }

  @override
  Future<Duration> getPosition(int playerId) async => position;

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}
