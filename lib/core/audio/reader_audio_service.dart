import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_failure.dart';
import 'reader_audio_api.dart';

enum AudioAvailability { unknown, loading, none, available, failed }

/// What is known about one chapter's audio.
@immutable
class ChapterAudioState {
  const ChapterAudioState(this.availability, {this.audio, this.failure});

  static const unknown = ChapterAudioState(AudioAvailability.unknown);

  final AudioAvailability availability;
  final ReaderAudio? audio;
  final ApiFailure? failure;
}

/// Reader audio for the whole app: the on/off flag, each chapter's audio, and
/// the playback metrics. Controls should be shown only while [enabled] is
/// true and the chapter is [AudioAvailability.available].
class ReaderAudioService extends ChangeNotifier {
  ReaderAudioService({
    required this.api,
    DateTime Function()? now,
    this.configTtl = const Duration(minutes: 5),
    this.configRetry = const Duration(minutes: 1),
  }) : _now = now ?? DateTime.now;

  final ReaderAudioApi api;
  final DateTime Function() _now;

  /// How long the flag is trusted, and how soon to ask again after a failure.
  final Duration configTtl, configRetry;

  final Map<String, ChapterAudioState> _chapters = {};
  final Map<String, Future<ChapterAudioState>> _loading = {};
  Future<void>? _configRequest;
  bool? _enabled;
  bool _configFailed = false;
  DateTime? _configAt;
  DateTime? _metricsBlockedUntil;
  int _generation = 0;
  bool _disposed = false;

  /// `null` until the flag has been read. A flag that cannot be read counts as
  /// off: controls stay hidden rather than appear and fail.
  bool? get enabled => _enabled;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Reads `GET /episodes/audio-config` unless a recent answer is held.
  Future<void> ensureConfig({bool force = false}) {
    final at = _configAt;
    if (!force && at != null) {
      final ttl = _configFailed ? configRetry : configTtl;
      if (_now().difference(at) < ttl) return Future.value();
    }
    final running = _configRequest;
    if (running != null) return running;
    // Only the request that is still current may clear itself: after a reset
    // an old one finishing must not make the new one look finished.
    final request = _configRequest = _readConfig();
    return request.whenComplete(() {
      if (identical(_configRequest, request)) _configRequest = null;
    });
  }

  Future<void> _readConfig() async {
    final generation = _generation;
    bool? next;
    try {
      next = await api.enabled();
    } on ApiFailure {
      next = null;
    }
    if (_disposed || generation != _generation) return;
    _configAt = _now();
    _configFailed = next == null;
    final changed = _enabled != (next ?? false);
    _enabled = next ?? false;
    if (changed) _notify();
  }

  ChapterAudioState stateOf(String episodeId) =>
      _chapters[episodeId] ?? ChapterAudioState.unknown;

  /// Safe to call while building: it starts after the frame, only when audio is
  /// on, and only for a chapter nothing is known about.
  void ensureChapter(String episodeId) {
    scheduleMicrotask(() async {
      if (_disposed) return;
      await ensureConfig();
      if (_disposed || _enabled != true) return;
      if (stateOf(episodeId).availability == AudioAvailability.unknown) {
        unawaited(load(episodeId));
      }
    });
  }

  /// Fetches the chapter's audio. A held answer is reused while its link has
  /// time left; [force] always asks again, to get a fresh link.
  Future<ChapterAudioState> load(String episodeId, {bool force = false}) {
    final held = stateOf(episodeId);
    if (!force &&
        held.availability == AudioAvailability.available &&
        !held.audio!.expiresSoon(_now())) {
      return Future.value(held);
    }
    if (!force && (held.availability == AudioAvailability.none)) {
      return Future.value(held);
    }
    final pending = _loading[episodeId];
    if (pending != null) return pending;
    late final Future<ChapterAudioState> run;
    run = _load(episodeId).whenComplete(() {
      if (identical(_loading[episodeId], run)) _loading.remove(episodeId);
    });
    return _loading[episodeId] = run;
  }

  Future<ChapterAudioState> _load(String episodeId) async {
    final generation = _generation;
    final before = stateOf(episodeId);
    // Keep showing a usable link while a new one is requested.
    if (before.availability != AudioAvailability.available) {
      _chapters[episodeId] = const ChapterAudioState(AudioAvailability.loading);
      _notify();
    }
    ChapterAudioState next;
    try {
      final audio = await api.audio(episodeId, now: _now());
      next = audio == null
          ? const ChapterAudioState(AudioAvailability.none)
          : ChapterAudioState(AudioAvailability.available, audio: audio);
    } on ApiFailure catch (failure) {
      next = ChapterAudioState(AudioAvailability.failed, failure: failure);
    }
    if (_disposed || generation != _generation) return next;
    _chapters[episodeId] = next;
    _notify();
    return next;
  }

  /// Fresh playback details for a player whose link is about to expire or has.
  Future<ReaderAudio?> refresh(String episodeId) async {
    final state = await load(episodeId, force: true);
    if (state.availability == AudioAvailability.failed) throw state.failure!;
    return state.audio;
  }

  /// Fire and forget: metrics never interrupt playback or show an error, and
  /// stop for a while after the server asks for a pause.
  void report(String episodeId, AudioMetric event, {int? durationMs}) {
    if (_disposed) return;
    final blocked = _metricsBlockedUntil;
    if (blocked != null && _now().isBefore(blocked)) return;
    unawaited(
      api
          .metric(episodeId, event, durationMs: durationMs)
          .then<void>(
            (_) {},
            onError: (Object error) {
              if (error is ApiFailure && error.isRateLimited) {
                _metricsBlockedUntil = _now().add(
                  error.retryAfter ?? const Duration(minutes: 1),
                );
              }
            },
          ),
    );
  }

  /// A different account may be entitled to different audio.
  void reset() {
    _generation++;
    _chapters.clear();
    _loading.clear();
    _enabled = null;
    _configFailed = false;
    _configAt = null;
    _configRequest = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// `null` keeps the audio the catalog itself supplies (demo catalog, tests).
final readerAudioServiceProvider = Provider<ReaderAudioService?>((ref) => null);
