import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

Map<String, dynamic> audioJson({
  Object? expiresAt = '2026-10-24T12:05:00.000Z',
  Object? playbackUrl = 'https://audio.example.test/a.mp3?sig=secret',
  Object? defaultVolume = 0.6,
  Object? loop = true,
}) => {
  'assetId': '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  'version': 2,
  'durationSeconds': 93.5,
  'sizeBytes': 1048576,
  'mimeType': 'audio/mpeg',
  'loop': loop,
  'defaultVolume': defaultVolume,
  'playbackUrl': playbackUrl,
  'expiresAt': ?expiresAt,
};

void main() {
  const episode = ApiHarness.episodeA;
  final fetchedAt = DateTime.utc(2026, 10, 24, 12);

  Future<(ApiHarness, ReaderAudioApi)> setUp() async {
    final h = ApiHarness();
    addTearDown(h.dispose);
    await h.start();
    return (h, ReaderAudioApi(public: h.public, optional: h.reader));
  }

  group('GET episodes/audio-config', () {
    test('reads the flag without sending credentials', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': true}),
      );

      expect(await api.enabled(), isTrue);
      expect(h.bearer(h.calls('GET', 'episodes/audio-config').single), isNull);
    });

    test('a disabled flag is false', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': false}),
      );
      expect(await api.enabled(), isFalse);
    });

    test('an answer without a boolean is rejected, never read as on', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': 'yes'}),
      );
      await expectLater(api.enabled(), throwsA(isA<ApiFailure>()));
    });
  });

  group('GET episodes/{id}/audio', () {
    test('parses everything the player needs', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': audioJson()}),
      );

      final audio = (await api.audio(episode, now: fetchedAt))!;

      expect(audio.playbackUrl, 'https://audio.example.test/a.mp3?sig=secret');
      expect(audio.expiresAt, DateTime.utc(2026, 10, 24, 12, 5));
      expect(audio.loop, isTrue);
      expect(audio.defaultVolume, 0.6);
      expect(audio.assetId, '3fa85f64-5717-4562-b3fc-2c963f66afa6');
      expect(audio.version, 2);
      expect(audio.mimeType, 'audio/mpeg');
      expect(audio.sizeBytes, 1048576);
      expect(audio.duration, const Duration(milliseconds: 93500));
    });

    test(
      'sends the token when signed in, because entitlement shapes the answer',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'episodes/$episode/audio',
          (_) => successReply({'audio': null}),
        );
        await api.audio(episode);
        expect(
          h.bearer(h.calls('GET', 'episodes/$episode/audio').single),
          startsWith('Bearer '),
        );
      },
    );

    test('null means the chapter has no audio', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': null}),
      );
      expect(await api.audio(episode), isNull);
    });

    test('a missing expiry is treated as the five minute maximum', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': audioJson(expiresAt: null)}),
      );
      final audio = (await api.audio(episode, now: fetchedAt))!;
      expect(audio.expiresAt, fetchedAt.add(const Duration(minutes: 5)));
    });

    test(
      'loop and volume fall back to the documented neutral values',
      () async {
        final (h, api) = await setUp();
        h.on(
          'GET',
          'episodes/$episode/audio',
          (_) => successReply({
            'audio': {'playbackUrl': 'https://audio.example.test/a.mp3'},
          }),
        );
        final audio = (await api.audio(episode, now: fetchedAt))!;
        expect(audio.loop, isFalse);
        expect(audio.defaultVolume, 1);
      },
    );

    test('volume is kept within 0 to 1', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': audioJson(defaultVolume: 7)}),
      );
      expect((await api.audio(episode))!.defaultVolume, 1);
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': audioJson(defaultVolume: -2)}),
      );
      expect((await api.audio(episode))!.defaultVolume, 0);
    });

    test('refuses a link that is not an absolute http(s) URL', () async {
      final (h, api) = await setUp();
      for (final bad in [
        '/relative.mp3',
        'ftp://x.example/a.mp3',
        'javascript:alert(1)',
        '',
      ]) {
        h.on(
          'GET',
          'episodes/$episode/audio',
          (_) => successReply({'audio': audioJson(playbackUrl: bad)}),
        );
        await expectLater(
          api.audio(episode),
          throwsA(isA<ApiFailure>()),
          reason: bad,
        );
      }
    });

    test('knows when a link is about to lapse', () {
      final audio = ReaderAudio(
        playbackUrl: 'https://x.example/a.mp3',
        expiresAt: fetchedAt.add(const Duration(minutes: 5)),
      );
      expect(audio.expiresSoon(fetchedAt), isFalse);
      expect(
        audio.expiresSoon(
          fetchedAt.add(const Duration(minutes: 4, seconds: 40)),
        ),
        isTrue,
      );
      expect(
        audio.expiresSoon(fetchedAt.add(const Duration(minutes: 6))),
        isTrue,
      );
    });

    test('each documented failure keeps its status', () async {
      final (h, api) = await setUp();
      for (final status in [400, 401, 403, 404, 409, 429, 503]) {
        h.on(
          'GET',
          'episodes/$episode/audio',
          (_) => jsonReply(<String, dynamic>{}, status: status),
        );
        await expectLater(
          api.audio(episode),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.statusCode, 'status', status)
                .having((e) => e.message, 'message', isNotEmpty),
          ),
          reason: '$status',
        );
      }
    });

    test('503 reads as audio being unavailable, in plain words', () async {
      final (h, api) = await setUp();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => jsonReply(<String, dynamic>{}, status: 503),
      );
      await expectLater(
        api.audio(episode),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            'Дуу түр ашиглах боломжгүй байна.',
          ),
        ),
      );
    });
  });

  group('POST episodes/{id}/audio/metrics', () {
    test(
      'sends the event and an elapsed time, and reads no body from the 204',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'episodes/$episode/audio/metrics',
          (_) => jsonReply(null, status: 204),
        );

        await api.metric(episode, AudioMetric.playbackStart, durationMs: 1200);
        await api.metric(episode, AudioMetric.playbackError);

        final calls = h.calls('POST', 'episodes/$episode/audio/metrics');
        expect(calls.first.data, {
          'event': 'playback-start',
          'durationMs': 1200,
        });
        expect(calls.last.data, {'event': 'playback-error'});
        expect(
          h.bearer(calls.first),
          isNull,
          reason: 'the endpoint needs no sign-in',
        );
      },
    );

    test(
      'keeps durationMs inside the 0–120000 range the server accepts',
      () async {
        final (h, api) = await setUp();
        h.on(
          'POST',
          'episodes/$episode/audio/metrics',
          (_) => jsonReply(null, status: 204),
        );
        await api.metric(episode, AudioMetric.buffering, durationMs: 9999999);
        await api.metric(episode, AudioMetric.buffering, durationMs: -5);
        final calls = h.calls('POST', 'episodes/$episode/audio/metrics');
        expect(calls.first.data['durationMs'], 120000);
        expect(calls.last.data['durationMs'], 0);
      },
    );

    test('names the three events exactly as the server expects', () {
      expect(AudioMetric.values.map((m) => m.wire), [
        'playback-start',
        'buffering',
        'playback-error',
      ]);
    });

    test('a 429 is reported to the caller', () async {
      final (h, api) = await setUp();
      h.on(
        'POST',
        'episodes/$episode/audio/metrics',
        (_) => errorReply(429, 'Түр хүлээнэ үү'),
      );
      await expectLater(
        api.metric(episode, AudioMetric.buffering),
        throwsA(
          isA<ApiFailure>().having((e) => e.isRateLimited, 'limited', isTrue),
        ),
      );
    });
  });
}
