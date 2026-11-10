import 'dart:async';

import 'package:dollsmanga_mobile_app/core/audio/audio_engine.dart';

/// Records what the session asks of a player and lets a test play the part of
/// the platform: phases, position, errors.
class FakeAudioEngine implements AudioEngine {
  final loads = <({String url, Duration? start})>[];
  final volumes = <double>[];
  final loops = <bool>[];
  final seeks = <Duration>[];
  int plays = 0, pauses = 0;
  bool disposed = false;

  /// When set, the next `load` fails with it.
  Object? loadError;

  final _phases = StreamController<AudioPhase>.broadcast(sync: true);
  final _playing = StreamController<bool>.broadcast(sync: true);
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _durations = StreamController<Duration?>.broadcast(sync: true);
  final _errors = StreamController<Object>.broadcast(sync: true);

  AudioPhase _phase = AudioPhase.idle;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  final Duration _duration = const Duration(minutes: 3);

  @override
  AudioPhase get phase => _phase;
  @override
  bool get playing => _isPlaying;
  @override
  Duration get position => _position;
  @override
  Duration? get duration => _duration;
  @override
  Stream<AudioPhase> get phases => _phases.stream;
  @override
  Stream<bool> get playingChanges => _playing.stream;
  @override
  Stream<Duration> get positions => _positions.stream;
  @override
  Stream<Duration?> get durations => _durations.stream;
  @override
  Stream<Object> get errors => _errors.stream;

  @override
  Future<void> load(String url, {Duration? start}) async {
    final failure = loadError;
    if (failure != null) {
      loadError = null;
      throw failure;
    }
    loads.add((url: url, start: start));
    _position = start ?? Duration.zero;
    emitPhase(AudioPhase.ready);
  }

  @override
  void play() {
    plays++;
    setPlaying(true);
  }

  @override
  Future<void> pause() async {
    pauses++;
    setPlaying(false);
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _position = position;
    if (_phase == AudioPhase.completed) emitPhase(AudioPhase.ready);
  }

  @override
  Future<void> setVolume(double volume) async => volumes.add(volume);

  @override
  Future<void> setLoop(bool loop) async => loops.add(loop);

  @override
  Future<void> dispose() async => disposed = true;

  // ---- the platform's side ----------------------------------------------

  void emitPhase(AudioPhase phase) {
    _phase = phase;
    _phases.add(phase);
  }

  void setPlaying(bool value) {
    _isPlaying = value;
    _playing.add(value);
  }

  void emitPosition(Duration value) {
    _position = value;
    _positions.add(value);
  }

  void emitError([Object error = 'playback failed']) => _errors.add(error);
}
