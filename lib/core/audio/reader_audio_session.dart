import 'dart:async';

import 'package:flutter/foundation.dart';

import '../network/api_failure.dart';
import 'audio_engine.dart';
import 'reader_audio_api.dart';

enum AudioStatus { loading, ready, failed }

/// Plays one chapter's audio and applies what the server specified: loop,
/// default volume, a link that expires, and the playback metrics.
///
/// The link is replaced when playing would start with it about to lapse, and
/// once more if playback fails after pausing for a long time, because a stream
/// that was open before the link expired keeps working until it is re-opened.
class ReaderAudioSession extends ChangeNotifier {
  ReaderAudioSession({
    required this.engine,
    required this._audio,
    required this.refresh,
    required this.report,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AudioEngine engine;

  /// Fetches fresh playback details; throws [ApiFailure].
  final Future<ReaderAudio?> Function() refresh;

  /// Records a metric; must never throw.
  final void Function(AudioMetric event, int? durationMs) report;
  final DateTime Function() _now;

  ReaderAudio _audio;
  AudioStatus status = AudioStatus.loading;
  String? error;
  bool muted = false, playing = false;
  Duration position = Duration.zero;
  Duration? duration;

  final List<StreamSubscription<Object?>> _subscriptions = [];
  AudioPhase _phase = AudioPhase.idle;
  DateTime? _playRequestedAt, _stalledAt, _lastBufferingReport;
  bool _startReported = false, _busy = false, _recovering = false;
  bool _disposed = false;
  int _errorReports = 0, _recoveries = 0;

  /// A normal stall is not worth reporting; a long one is.
  static const _minStall = Duration(milliseconds: 500);
  static const _stallReportGap = Duration(seconds: 10);
  static const _maxErrorReports = 3;

  /// Automatic link renewals after playback errors, per press of play.
  static const _maxRecoveries = 2;

  /// Sound is coming out: ready, playing, not muted and not stalled.
  bool get audible =>
      status == AudioStatus.ready &&
      playing &&
      !muted &&
      _phase == AudioPhase.ready;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    _subscriptions
      ..add(engine.phases.listen(_onPhase))
      ..add(engine.playingChanges.listen(_onPlaying))
      ..add(engine.positions.listen(_onPosition))
      ..add(engine.durations.listen(_onDuration))
      ..add(engine.errors.listen(_onEngineError));
    await _open(_audio, resume: Duration.zero);
  }

  Future<void> _open(ReaderAudio audio, {required Duration resume}) async {
    status = AudioStatus.loading;
    error = null;
    _notify();
    try {
      await engine.setLoop(audio.loop);
      await engine.setVolume(muted ? 0 : audio.defaultVolume);
      await engine.load(
        audio.playbackUrl,
        start: resume == Duration.zero ? null : resume,
      );
    } catch (_) {
      if (_disposed) return;
      _fail('Дуу ачаалж чадсангүй. Дахин оролдоно уу.', playback: true);
      return;
    }
    if (_disposed) return;
    _audio = audio;
    duration = engine.duration ?? audio.duration;
    status = AudioStatus.ready;
    _notify();
  }

  void _fail(String message, {bool playback = false}) {
    status = AudioStatus.failed;
    error = message;
    playing = false;
    if (playback && _errorReports < _maxErrorReports) {
      _errorReports++;
      report(AudioMetric.playbackError, null);
    }
    _notify();
  }

  /// Opens fresh playback details at [resume]. Returns whether it is ready.
  Future<bool> _renew({required Duration resume}) async {
    try {
      final fresh = await refresh();
      if (_disposed) return false;
      if (fresh == null) {
        _fail('Энэ бүлгийн дуу олдсонгүй.');
        return false;
      }
      await _open(fresh, resume: resume);
      return !_disposed && status == AudioStatus.ready;
    } on ApiFailure catch (failure) {
      if (!_disposed) _fail(failure.message);
      return false;
    }
  }

  Future<void> togglePlay() async {
    if (_disposed || _busy) return;
    if (status == AudioStatus.failed) return retry();
    if (status != AudioStatus.ready) return;
    if (engine.playing) {
      await engine.pause();
      return;
    }
    _busy = true;
    _recoveries = 0;
    try {
      if (_audio.expiresSoon(_now()) &&
          !await _renew(resume: engine.position)) {
        return;
      }
      if (_disposed) return;
      if (engine.phase == AudioPhase.completed) {
        await engine.seek(Duration.zero);
      }
      _playRequestedAt = _now();
      engine.play();
    } finally {
      _busy = false;
    }
  }

  /// Tries again with a fresh link, from where playback stopped.
  Future<void> retry() async {
    if (_disposed || _busy) return;
    _busy = true;
    _recoveries = 0;
    try {
      await _renew(resume: position);
    } finally {
      _busy = false;
    }
  }

  Future<void> toggleMute() async {
    muted = !muted;
    _notify();
    await engine.setVolume(muted ? 0 : _audio.defaultVolume);
  }

  Future<void> seek(Duration to) async {
    final end = duration;
    final target = end != null && to > end ? end : to;
    await engine.seek(target.isNegative ? Duration.zero : target);
  }

  /// Another player took focus, or the app left the foreground.
  void pause() {
    if (!_disposed) unawaited(engine.pause());
  }

  // ---- engine events -----------------------------------------------------

  void _onPhase(AudioPhase next) {
    final before = _phase;
    _phase = next;
    if (next == AudioPhase.buffering &&
        before == AudioPhase.ready &&
        engine.playing) {
      _stalledAt = _now();
    } else if (_stalledAt != null &&
        (next == AudioPhase.ready || next == AudioPhase.completed)) {
      final stalled = _now().difference(_stalledAt!);
      _stalledAt = null;
      final last = _lastBufferingReport;
      if (stalled >= _minStall &&
          (last == null || _now().difference(last) >= _stallReportGap)) {
        _lastBufferingReport = _now();
        report(AudioMetric.buffering, stalled.inMilliseconds);
      }
    }
    _maybeReportStart();
    _notify();
  }

  void _onPlaying(bool value) {
    playing = value;
    _maybeReportStart();
    _notify();
  }

  void _onPosition(Duration value) {
    position = value;
    _notify();
  }

  void _onDuration(Duration? value) {
    if (value != null) duration = value;
    _notify();
  }

  /// One start per session: playback is audible, after the viewer asked.
  void _maybeReportStart() {
    final asked = _playRequestedAt;
    if (_startReported ||
        asked == null ||
        !engine.playing ||
        _phase != AudioPhase.ready) {
      return;
    }
    _startReported = true;
    report(AudioMetric.playbackStart, _now().difference(asked).inMilliseconds);
  }

  Future<void> _onEngineError(Object _) async {
    if (_disposed || _recovering) return;
    _recovering = true;
    try {
      final resume = engine.position;
      final wasPlaying = engine.playing;
      if (_errorReports < _maxErrorReports) {
        _errorReports++;
        report(AudioMetric.playbackError, null);
      }
      if (++_recoveries > _maxRecoveries) {
        _fail('Дуу тоглуулж чадсангүй. Дахин оролдоно уу.');
        return;
      }
      // The first failure is most likely a link that lapsed while paused.
      if (await _renew(resume: resume) && wasPlaying && !_disposed) {
        engine.play();
      }
    } finally {
      _recovering = false;
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(engine.dispose());
    super.dispose();
  }
}
