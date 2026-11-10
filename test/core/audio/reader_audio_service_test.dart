import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_service.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

Map<String, dynamic> _audio(
  DateTime expires, {
  String url = 'https://audio.example.test/a.mp3',
}) => {
  'playbackUrl': url,
  'expiresAt': expires.toIso8601String(),
  'loop': true,
  'defaultVolume': 0.5,
};

void main() {
  const episode = ApiHarness.episodeA;
  late ApiHarness h;
  late ReaderAudioService service;
  late DateTime clock;

  Future<void> boot({bool enabled = true}) async {
    h = ApiHarness();
    await h.start();
    clock = DateTime.utc(2026, 10, 24, 12);
    h.on(
      'GET',
      'episodes/audio-config',
      (_) => successReply({'enabled': enabled}),
    );
    service = ReaderAudioService(
      api: ReaderAudioApi(public: h.public, optional: h.reader),
      now: () => clock,
    );
    addTearDown(() {
      service.dispose();
      h.dispose();
    });
  }

  List<RequestOptions> configCalls() => h.calls('GET', 'episodes/audio-config');
  List<RequestOptions> audioCalls([String id = episode]) =>
      h.calls('GET', 'episodes/$id/audio');

  group('feature flag', () {
    test('is unknown until read, then follows the server', () async {
      await boot();
      expect(service.enabled, isNull);
      await service.ensureConfig();
      expect(service.enabled, isTrue);
    });

    test('is read again only after its time is up', () async {
      await boot();
      await service.ensureConfig();
      await service.ensureConfig();
      expect(configCalls(), hasLength(1));

      clock = clock.add(const Duration(minutes: 6));
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': false}),
      );
      await service.ensureConfig();
      expect(configCalls(), hasLength(2));
      expect(service.enabled, isFalse);
    });

    test('an unreadable flag hides the controls and is retried soon', () async {
      await boot();
      h.on('GET', 'episodes/audio-config', (_) => errorReply(500, 'Алдаа'));
      await service.ensureConfig();
      expect(service.enabled, isFalse);

      clock = clock.add(const Duration(seconds: 30));
      await service.ensureConfig();
      expect(configCalls(), hasLength(1), reason: 'too soon');

      clock = clock.add(const Duration(seconds: 40));
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': true}),
      );
      await service.ensureConfig();
      expect(service.enabled, isTrue);
    });

    test('concurrent readers share one request', () async {
      await boot();
      await Future.wait([service.ensureConfig(), service.ensureConfig()]);
      expect(configCalls(), hasLength(1));
    });
  });

  group('chapters', () {
    test('nothing is asked of the server while audio is off', () async {
      await boot(enabled: false);
      service.ensureChapter(episode);
      await pumpEventQueue();
      expect(audioCalls(), isEmpty);
      expect(service.stateOf(episode).availability, AudioAvailability.unknown);
    });

    test('a chapter with audio becomes available once', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({
          'audio': _audio(clock.add(const Duration(minutes: 5))),
        }),
      );

      service.ensureChapter(episode);
      service.ensureChapter(episode);
      await pumpEventQueue();
      service.ensureChapter(episode);
      await pumpEventQueue();

      final state = service.stateOf(episode);
      expect(state.availability, AudioAvailability.available);
      expect(state.audio!.loop, isTrue);
      expect(state.audio!.defaultVolume, 0.5);
      expect(audioCalls(), hasLength(1));
    });

    test('a chapter without audio is none, and stays none', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': null}),
      );
      service.ensureChapter(episode);
      await pumpEventQueue();
      expect(service.stateOf(episode).availability, AudioAvailability.none);

      await service.load(episode);
      expect(audioCalls(), hasLength(1));
    });

    test('a held link is reused until it is about to lapse', () async {
      await boot();
      var n = 0;
      h.on('GET', 'episodes/$episode/audio', (_) {
        n++;
        return successReply({
          'audio': _audio(
            clock.add(const Duration(minutes: 5)),
            url: 'https://audio.example.test/$n.mp3',
          ),
        });
      });

      await service.load(episode);
      clock = clock.add(const Duration(minutes: 2));
      final reused = await service.load(episode);
      expect(reused.audio!.playbackUrl, endsWith('/1.mp3'));
      expect(audioCalls(), hasLength(1));

      clock = clock.add(const Duration(minutes: 2, seconds: 40));
      final renewed = await service.load(episode);
      expect(renewed.audio!.playbackUrl, endsWith('/2.mp3'));
      expect(audioCalls(), hasLength(2));
    });

    test('refresh always asks for a new link', () async {
      await boot();
      var n = 0;
      h.on('GET', 'episodes/$episode/audio', (_) {
        n++;
        return successReply({
          'audio': _audio(
            clock.add(const Duration(minutes: 5)),
            url: 'https://audio.example.test/$n.mp3',
          ),
        });
      });
      await service.load(episode);
      final fresh = await service.refresh(episode);
      expect(fresh!.playbackUrl, endsWith('/2.mp3'));
    });

    test('refresh reports why audio cannot be had', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => errorReply(403, 'Premium шаардлагатай'),
      );
      await expectLater(
        service.refresh(episode),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.message,
            'message',
            'Premium шаардлагатай',
          ),
        ),
      );
      final state = service.stateOf(episode);
      expect(state.availability, AudioAvailability.failed);
      expect(state.failure!.isForbidden, isTrue);
    });

    test('a refresh that finds the audio gone returns null', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({'audio': null}),
      );
      expect(await service.refresh(episode), isNull);
    });

    test('a failed chapter can be asked again', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => errorReply(503, 'Аудио унтраалттай'),
      );
      await service.load(episode);
      expect(service.stateOf(episode).failure!.isUnavailable, isTrue);

      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({
          'audio': _audio(clock.add(const Duration(minutes: 5))),
        }),
      );
      await service.load(episode);
      expect(
        service.stateOf(episode).availability,
        AudioAvailability.available,
      );
    });

    test('a new account starts from nothing', () async {
      await boot();
      h.on(
        'GET',
        'episodes/$episode/audio',
        (_) => successReply({
          'audio': _audio(clock.add(const Duration(minutes: 5))),
        }),
      );
      await service.ensureConfig();
      await service.load(episode);

      service.reset();

      expect(service.enabled, isNull);
      expect(service.stateOf(episode).availability, AudioAvailability.unknown);
    });

    test('an old flag request finishing does not hide the new one', () async {
      await boot();
      final gates = [Completer<ResponseBody>(), Completer<ResponseBody>()];
      var asked = 0;
      h.on('GET', 'episodes/audio-config', (_) => gates[asked++].future);

      final first = service.ensureConfig();
      service.reset();
      final second = service.ensureConfig();
      gates[0].complete(successReply({'enabled': true}));
      await first;
      final third = service.ensureConfig();
      gates[1].complete(successReply({'enabled': true}));
      await Future.wait([second, third]);

      expect(configCalls(), hasLength(2), reason: 'the third joins the second');
      expect(service.enabled, isTrue);
    });

    test('a late answer from the previous account is dropped', () async {
      await boot();
      final gate = Completer<ResponseBody>();
      h.on('GET', 'episodes/$episode/audio', (_) => gate.future);
      final loading = service.load(episode);
      service.reset();
      gate.complete(
        successReply({'audio': _audio(clock.add(const Duration(minutes: 5)))}),
      );
      await loading;
      expect(service.stateOf(episode).availability, AudioAvailability.unknown);
    });
  });

  group('metrics', () {
    test('are sent without waiting and a failure is never thrown', () async {
      await boot();
      h.on(
        'POST',
        'episodes/$episode/audio/metrics',
        (_) => errorReply(500, 'Алдаа'),
      );
      service.report(episode, AudioMetric.playbackError);
      await pumpEventQueue();
      expect(h.calls('POST', 'episodes/$episode/audio/metrics'), hasLength(1));
    });

    test('pause for as long as the server asks after a rate limit', () async {
      await boot();
      h.on(
        'POST',
        'episodes/$episode/audio/metrics',
        (_) => errorReply(
          429,
          'Түр хүлээнэ үү',
          headers: {
            'retry-after': ['60'],
          },
        ),
      );
      service.report(episode, AudioMetric.buffering, durationMs: 800);
      await pumpEventQueue();

      service.report(episode, AudioMetric.buffering, durationMs: 900);
      await pumpEventQueue();
      expect(h.calls('POST', 'episodes/$episode/audio/metrics'), hasLength(1));

      clock = clock.add(const Duration(seconds: 61));
      service.report(episode, AudioMetric.buffering, durationMs: 900);
      await pumpEventQueue();
      expect(h.calls('POST', 'episodes/$episode/audio/metrics'), hasLength(2));
    });
  });
}
