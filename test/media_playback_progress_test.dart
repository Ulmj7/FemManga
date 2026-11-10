import 'dart:async';

import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/media/media_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'support/fake_video_player_platform.dart';

void main() {
  late FakeVideoPlayerPlatform platform;
  late VideoPlayerPlatform previousPlatform;
  final progress = find.byKey(const ValueKey('video-playback-progress'));

  setUp(() {
    previousPlatform = VideoPlayerPlatform.instance;
    platform = FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = platform;
  });

  tearDown(() => VideoPlayerPlatform.instance = previousPlatform);

  Future<MediaPreviewState> pumpPlayer(
    WidgetTester tester, {
    VideoSession? session,
    bool showProgress = true,
    bool autoplay = true,
    double? progressOverlayBottom,
    double progressOverlayHeight = 48,
    GlobalKey<MediaPreviewState>? playerKey,
    MediaRef media = const MediaRef('clip.mp4'),
  }) async {
    final key = playerKey ?? GlobalKey<MediaPreviewState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: MediaPreview(
            key: key,
            media: media,
            autoplay: autoplay,
            session: session,
            overlayControls: true,
            showPlaybackProgress: showProgress,
            playbackProgressOverlayBottom: progressOverlayBottom,
            playbackProgressOverlayHeight: progressOverlayHeight,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return key.currentState!;
  }

  for (final videoSize in [
    const Size(1080, 1080),
    const Size(1080, 1920),
    const Size(1920, 1080),
  ]) {
    testWidgets(
      'overlay progress preserves full-canvas video geometry for $videoSize',
      (tester) async {
        const viewport = Size(390, 844);
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        platform.videoSize = videoSize;
        final key = GlobalKey<MediaPreviewState>();
        final picture = find.byKey(const ValueKey('video-picture'));
        Rect pictureRect() => Rect.fromPoints(
          tester.getTopLeft(picture),
          tester.getBottomRight(picture),
        );
        final state = await pumpPlayer(
          tester,
          playerKey: key,
          showProgress: false,
          progressOverlayBottom: 100,
        );
        final original = pictureRect();
        final pictureElement = tester.element(picture);
        final aspect = videoSize.aspectRatio;
        final expectedWidth = (viewport.height * aspect).clamp(
          0.0,
          viewport.width,
        );
        final expectedHeight = (viewport.width / aspect).clamp(
          0.0,
          viewport.height,
        );
        expect(original.width, closeTo(expectedWidth, .01));
        expect(original.height, closeTo(expectedHeight, .01));
        expect(original.center.dx, closeTo(viewport.width / 2, .01));
        expect(original.center.dy, closeTo(viewport.height / 2, .01));

        final updated = await pumpPlayer(
          tester,
          playerKey: key,
          progressOverlayBottom: 100,
        );
        expect(updated, same(state));
        expect(tester.element(picture), same(pictureElement));
        expect(pictureRect(), original);
        expect(
          tester.getRect(progress).bottom,
          closeTo(viewport.height - 100, .01),
        );
        expect(tester.getRect(progress).height, 48);

        await pumpPlayer(
          tester,
          playerKey: key,
          showProgress: false,
          progressOverlayBottom: 100,
        );
        expect(progress, findsNothing);
        expect(tester.element(picture), same(pictureElement));
        expect(pictureRect(), original);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'overlay progress reveals its thumb while seeking once on release',
    (tester) async {
      final session = VideoSession();
      final state = await pumpPlayer(
        tester,
        session: session,
        progressOverlayBottom: 204,
        progressOverlayHeight: 24,
      );
      final controller = state.controller!;
      expect(controller.value.isPlaying, isTrue);
      await controller.seekTo(const Duration(seconds: 12));
      await tester.pump();
      expect(tester.widget<Slider>(progress).value, 12000);
      expect(tester.widget<Slider>(progress).max, 120000);
      Rect trackRect() {
        final theme = SliderTheme.of(tester.element(progress));
        return theme.trackShape!.getPreferredRect(
          parentBox: tester.renderObject<RenderBox>(progress),
          sliderTheme: theme,
          isEnabled: true,
        );
      }

      expect(SliderTheme.of(tester.element(progress)).trackHeight, 2);
      expect(trackRect().height, 2);
      expect(trackRect().bottom, tester.getSize(progress).height);
      expect(
        (SliderTheme.of(tester.element(progress)).thumbShape
                as RoundSliderThumbShape)
            .enabledThumbRadius,
        0,
      );
      expect(find.byKey(const ValueKey('video-playback-time')), findsNothing);
      expect(tester.getSize(progress).height, 24);
      platform.seeks.clear();

      final slider = tester.widget<Slider>(progress);
      slider.onChangeStart!(12000);
      await tester.pump();
      expect(controller.value.isPlaying, isFalse);
      expect(
        (SliderTheme.of(tester.element(progress)).thumbShape
                as RoundSliderThumbShape)
            .enabledThumbRadius,
        5,
      );
      expect(trackRect().center.dy + 5, tester.getSize(progress).height);
      slider.onChanged!(60000);
      await tester.pump();
      expect(tester.widget<Slider>(progress).value, 60000);
      expect(find.text('01:00 / 02:00'), findsOneWidget);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('video-playback-time')))
            .bottom,
        lessThan(tester.getRect(progress).top + trackRect().top),
      );
      expect(platform.seeks, isEmpty);
      tester.widget<Slider>(progress).onChangeEnd!(60000);
      await tester.pump();
      await tester.pump();
      expect(platform.seeks, [const Duration(seconds: 60)]);
      expect(session.position, const Duration(seconds: 60));
      expect(controller.value.isPlaying, isTrue);
      expect(find.byKey(const ValueKey('video-playback-time')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets('seeking respects a manual pause and focus changes', (
    tester,
  ) async {
    final session = VideoSession();
    final state = await pumpPlayer(tester, session: session);
    state.togglePlay();
    await tester.pump();
    expect(session.userPaused, isTrue);
    var slider = tester.widget<Slider>(progress);
    slider.onChangeStart!(0);
    slider.onChanged!(30000);
    slider.onChangeEnd!(30000);
    await tester.pump();
    await tester.pump();
    expect(state.controller!.value.isPlaying, isFalse);
    expect(session.userPaused, isTrue);

    state.togglePlay();
    await tester.pump();
    expect(state.controller!.value.isPlaying, isTrue);
    slider = tester.widget<Slider>(progress);
    slider.onChangeStart!(30000);
    slider.onChanged!(45000);
    MediaFocus.pauseAll();
    slider.onChangeEnd!(45000);
    await tester.pump();
    await tester.pump();
    expect(state.controller!.value.isPlaying, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('backgrounding during a seek prevents playback resuming', (
    tester,
  ) async {
    final state = await pumpPlayer(tester);
    final slider = tester.widget<Slider>(progress);
    slider.onChangeStart!(0);
    slider.onChanged!(45000);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    slider.onChangeEnd!(45000);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(state.controller!.value.isPlaying, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  for (final background in [false, true]) {
    testWidgets(
      'end rewind cannot restart after ${background ? 'backgrounding' : 'focus loss'}',
      (tester) async {
        if (background) {
          addTearDown(
            () => tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            ),
          );
        }
        final state = await pumpPlayer(tester);
        final gate = Completer<void>();
        platform.rewindGate = gate;
        addTearDown(() {
          if (!gate.isCompleted) gate.complete();
        });
        platform.seeks.clear();
        platform.calls.clear();
        final slider = tester.widget<Slider>(progress);
        slider.onChangeStart!(0);
        slider.onChanged!(120000);
        slider.onChangeEnd!(120000);
        await tester.pump();
        await tester.pump();
        // Reaching the last frame requires an asynchronous rewind before play.
        expect(platform.seeks, [const Duration(seconds: 120), Duration.zero]);
        expect(state.controller!.value.isPlaying, isFalse);
        if (background) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
        } else {
          MediaFocus.pauseAll();
        }
        gate.complete();
        await tester.pump();
        await tester.pump();
        if (background) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pump();
        }
        expect(state.controller!.value.isPlaying, isFalse);
        expect(
          platform.calls.where((call) => call.startsWith('play:')),
          isEmpty,
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets('a player initialized while backgrounded does not autoplay', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    // Flutter builds no frames while the app is paused, so the player has to be
    // mounted first. Its native initialization then finishes in the background.
    platform.initializeImmediately = false;
    final state = await pumpPlayer(tester);
    expect(state.controller!.value.isInitialized, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    platform.initializePlayer(0);
    await tester.pump(const Duration(milliseconds: 10));
    expect(state.controller!.value.isInitialized, isTrue);
    expect(state.controller!.value.isPlaying, isFalse);
    expect(platform.calls.where((call) => call.startsWith('play:')), isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(state.controller!.value.isPlaying, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('progress is opt-in and hidden when the duration is unknown', (
    tester,
  ) async {
    await pumpPlayer(tester, showProgress: false);
    expect(progress, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    platform.duration = Duration.zero;
    await pumpPlayer(tester);
    expect(progress, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    platform.duration = const Duration(seconds: 120);
    platform.initializeImmediately = false;
    await pumpPlayer(tester);
    expect(progress, findsNothing);
    for (final id in platform.streams.keys) {
      platform.initializePlayer(id);
    }
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    await pumpPlayer(
      tester,
      media: const MediaRef(
        'https://www.youtube.com/watch?v=example',
        asset: false,
      ),
    );
    expect(progress, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('progress disappears on a native playback error', (tester) async {
    final state = await pumpPlayer(tester);
    expect(progress, findsOneWidget);
    state.controller!.value = state.controller!.value.copyWith(
      errorDescription: 'Playback failed',
    );
    await tester.pump();
    expect(progress, findsNothing);
    expect(find.text('Видео ачаалсангүй'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
