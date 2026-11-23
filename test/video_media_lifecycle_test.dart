import 'dart:async';

import 'package:dishcrave_flutter/l10n/app_localizations.dart';
import 'package:dishcrave_flutter/widgets.dart';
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
  final _events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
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
  Future<void> setVolume(int playerId, double volume) async {}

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
  Future<Duration> getPosition(int playerId) async => Duration.zero;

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
