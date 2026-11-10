import 'dart:async';

import 'package:flutter/widgets.dart';
// Exercise the installed video_player plugin without native platform channels.
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  bool initializeImmediately = true;
  Duration duration = const Duration(seconds: 120);
  Size videoSize = const Size(1080, 1920);
  final streams = <int, StreamController<VideoEvent>>{};
  final positions = <int, Duration>{};
  final volumes = <int, double>{};
  final seeks = <Duration>[];
  final calls = <String>[];
  Completer<void>? rewindGate;
  int _nextId = 0;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _nextId++;
    streams[id] = StreamController<VideoEvent>();
    positions[id] = Duration.zero;
    if (initializeImmediately) initializePlayer(id);
    return id;
  }

  void initializePlayer(int id) => streams[id]!.add(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: duration,
      size: videoSize,
    ),
  );

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => streams[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose:$playerId');
    await streams.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) async => calls.add('play:$playerId');

  @override
  Future<void> pause(int playerId) async => calls.add('pause:$playerId');

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    seeks.add(position);
    if (position == Duration.zero) await rewindGate?.future;
    positions[playerId] = position;
  }

  @override
  Future<Duration> getPosition(int playerId) async => positions[playerId]!;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {
    volumes[playerId] = volume;
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Color(0xFF000000));
}
