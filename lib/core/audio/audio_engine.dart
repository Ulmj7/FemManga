import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

enum AudioPhase { idle, loading, buffering, ready, completed }

/// The part of an audio player that reader playback needs. The plugin sits
/// behind it so the playback rules can be tested without a platform channel.
abstract interface class AudioEngine {
  AudioPhase get phase;
  bool get playing;
  Duration get position;
  Duration? get duration;

  Stream<AudioPhase> get phases;
  Stream<bool> get playingChanges;
  Stream<Duration> get positions;
  Stream<Duration?> get durations;

  /// Failures after loading succeeded, for example a link that expired.
  Stream<Object> get errors;

  /// Prepares [url]; throws if it cannot be opened.
  Future<void> load(String url, {Duration? start});

  /// Starts playback and returns at once.
  void play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setLoop(bool loop);
  Future<void> dispose();
}

class JustAudioEngine implements AudioEngine {
  JustAudioEngine([AudioPlayer? player]) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  static AudioPhase _phase(ProcessingState state) => switch (state) {
    ProcessingState.idle => AudioPhase.idle,
    ProcessingState.loading => AudioPhase.loading,
    ProcessingState.buffering => AudioPhase.buffering,
    ProcessingState.ready => AudioPhase.ready,
    ProcessingState.completed => AudioPhase.completed,
  };

  @override
  AudioPhase get phase => _phase(_player.processingState);
  @override
  bool get playing => _player.playing;
  @override
  Duration get position => _player.position;
  @override
  Duration? get duration => _player.duration;

  @override
  Stream<AudioPhase> get phases =>
      _player.processingStateStream.map(_phase).distinct();
  @override
  Stream<bool> get playingChanges => _player.playingStream;
  @override
  Stream<Duration> get positions => _player.positionStream;
  @override
  Stream<Duration?> get durations => _player.durationStream;
  @override
  Stream<Object> get errors => _player.errorStream;

  @override
  Future<void> load(String url, {Duration? start}) async {
    await _player.setUrl(url, initialPosition: start);
  }

  @override
  void play() => unawaited(_player.play());

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> setLoop(bool loop) =>
      _player.setLoopMode(loop ? LoopMode.one : LoopMode.off);

  @override
  Future<void> dispose() => _player.dispose();
}

/// How reader audio makes its player. Tests replace it with a fake.
final audioEngineFactoryProvider = Provider<AudioEngine Function()>(
  (ref) => JustAudioEngine.new,
);
