import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../network/api_failure.dart';
import '../network/api_json.dart';

/// Playback details of one chapter's background audio.
///
/// [playbackUrl] is a signed link that is valid for at most five minutes.
/// It is never logged or shown, and it is fetched again when [expiresAt] is
/// near.
@immutable
class ReaderAudio {
  const ReaderAudio({
    required this.playbackUrl,
    required this.expiresAt,
    this.assetId,
    this.version,
    this.durationSeconds,
    this.sizeBytes,
    this.mimeType,
    this.loop = false,
    this.defaultVolume = 1,
  });

  factory ReaderAudio.fromJson(Object? value, {required DateTime fetchedAt}) {
    final json = apiObject(value);
    final url = apiString(json, 'playbackUrl');
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw const FormatException('Invalid playback URL');
    }
    final volume = json['defaultVolume'];
    return ReaderAudio(
      playbackUrl: url,
      // The server promises no more than five minutes if it omits the time.
      expiresAt:
          apiOptionalDate(json['expiresAt']) ??
          fetchedAt.add(const Duration(minutes: 5)),
      assetId: apiOptionalString(json['assetId']),
      version: apiOptionalInt(json['version']),
      durationSeconds: json['durationSeconds'] is num
          ? (json['durationSeconds'] as num).toDouble()
          : null,
      sizeBytes: apiOptionalInt(json['sizeBytes']),
      mimeType: apiOptionalString(json['mimeType']),
      loop: json['loop'] == true,
      defaultVolume: volume is num && volume.isFinite
          ? volume.toDouble().clamp(0.0, 1.0)
          : 1,
    );
  }

  final String playbackUrl;
  final DateTime expiresAt;
  final String? assetId, mimeType;
  final int? version, sizeBytes;
  final double? durationSeconds;
  final bool loop;
  final double defaultVolume;

  /// The link should be replaced before it is used again.
  bool expiresSoon(
    DateTime now, [
    Duration margin = const Duration(seconds: 30),
  ]) => !expiresAt.isAfter(now.add(margin));

  Duration? get duration => durationSeconds == null
      ? null
      : Duration(milliseconds: (durationSeconds! * 1000).round());
}

/// What the player reports to `POST /episodes/{id}/audio/metrics`.
enum AudioMetric {
  playbackStart('playback-start'),
  buffering('buffering'),
  playbackError('playback-error');

  const AudioMetric(this.wire);
  final String wire;
}

/// The three documented reader-audio endpoints.
class ReaderAudioApi {
  ReaderAudioApi({required this.public, required this.optional});

  /// No credentials: the feature flag and the metrics endpoint are public.
  final Dio public;

  /// Optional bearer: entitlement (ownership, premium, age) shapes the answer.
  final Dio optional;

  /// The server accepts `durationMs` from 0 to 120000.
  static const maxDurationMs = 120000;

  /// `GET /episodes/audio-config`: whether audio is switched on at all.
  Future<bool> enabled() async {
    final response = await sendApi(
      public,
      'GET',
      'episodes/audio-config',
      messages: ApiMessages.audio,
    );
    try {
      final data = apiObject(apiEnvelopeData(response.data));
      if (data['enabled'] is! bool) {
        throw const FormatException('Missing enabled flag');
      }
      return data['enabled'] as bool;
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.audio);
    }
  }

  /// `GET /episodes/{id}/audio`. `null` means the chapter has no audio, or the
  /// feature is off; the two are not distinguished by the server.
  Future<ReaderAudio?> audio(String episodeId, {DateTime? now}) async {
    final response = await sendApi(
      optional,
      'GET',
      'episodes/${Uri.encodeComponent(episodeId)}/audio',
      messages: ApiMessages.audio,
    );
    try {
      final data = apiObject(apiEnvelopeData(response.data));
      final audio = data['audio'];
      if (audio == null) return null;
      return ReaderAudio.fromJson(audio, fetchedAt: now ?? DateTime.now());
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.audio);
    }
  }

  /// `POST /episodes/{id}/audio/metrics`, `204 No Content`. [durationMs] is an
  /// elapsed time in milliseconds and is left out when unknown; the server
  /// accepts only 0–120000 and rejects any other field.
  Future<void> metric(
    String episodeId,
    AudioMetric event, {
    int? durationMs,
  }) async {
    await sendApi(
      public,
      'POST',
      'episodes/${Uri.encodeComponent(episodeId)}/audio/metrics',
      body: {
        'event': event.wire,
        'durationMs': ?durationMs?.clamp(0, maxDurationMs),
      },
      success: const {200, 204},
      messages: ApiMessages.audio,
    );
  }
}
