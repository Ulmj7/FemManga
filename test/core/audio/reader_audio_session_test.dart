import 'package:dollsmanga_mobile_app/core/audio/audio_engine.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_session.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_audio_engine.dart';

void main() {
  late FakeAudioEngine engine;
  late ReaderAudioSession session;
  late DateTime clock;
  late List<(AudioMetric, int?)> metrics;
  late ReaderAudio current;
  late int refreshes;
  Future<ReaderAudio?> Function() refresh = () async => null;

  ReaderAudio audio(
    String name, {
    bool loop = false,
    double volume = 0.4,
    Duration life = const Duration(minutes: 5),
  }) => ReaderAudio(
    playbackUrl: 'https://audio.example.test/$name.mp3',
    expiresAt: clock.add(life),
    loop: loop,
    defaultVolume: volume,
  );

  Future<void> boot({bool loop = false, double volume = 0.4}) async {
    clock = DateTime.utc(2026, 10, 24, 12);
    engine = FakeAudioEngine();
    metrics = [];
    refreshes = 0;
    current = audio('first', loop: loop, volume: volume);
    refresh = () async {
      refreshes++;
      return audio('renewed-$refreshes', loop: loop, volume: volume);
    };
    session = ReaderAudioSession(
      engine: engine,
      audio: current,
      refresh: () => refresh(),
      report: (event, ms) => metrics.add((event, ms)),
      now: () => clock,
    );
    addTearDown(session.dispose);
    await session.start();
  }

  group('opening', () {
    test(
      'applies the server\'s loop and default volume before playing',
      () async {
        await boot(loop: true, volume: 0.4);
        expect(engine.loops, [true]);
        expect(engine.volumes, [0.4]);
        expect(engine.loads.single.url, 'https://audio.example.test/first.mp3');
        expect(session.status, AudioStatus.ready);
        expect(session.duration, const Duration(minutes: 3));
        expect(engine.plays, 0, reason: 'nothing plays until the viewer asks');
      },
    );

    test(
      'a link that cannot be opened is a failure and a playback-error metric',
      () async {
        clock = DateTime.utc(2026, 10, 24, 12);
        engine = FakeAudioEngine()..loadError = StateError('network');
        metrics = [];
        session = ReaderAudioSession(
          engine: engine,
          audio: audio('bad'),
          refresh: () async => audio('again'),
          report: (e, ms) => metrics.add((e, ms)),
          now: () => clock,
        );
        addTearDown(session.dispose);

        await session.start();

        expect(session.status, AudioStatus.failed);
        expect(session.error, isNotNull);
        expect(metrics, [(AudioMetric.playbackError, null)]);
      },
    );

    test('retry opens a fresh link where it left off', () async {
      clock = DateTime.utc(2026, 10, 24, 12);
      engine = FakeAudioEngine()..loadError = StateError('network');
      refreshes = 0;
      session = ReaderAudioSession(
        engine: engine,
        audio: audio('bad'),
        refresh: () async {
          refreshes++;
          return audio('retry');
        },
        report: (e, ms) {},
        now: () => clock,
      );
      addTearDown(session.dispose);
      await session.start();
      engine.emitPosition(const Duration(seconds: 42));

      await session.retry();

      expect(session.status, AudioStatus.ready);
      expect(engine.loads.single.url, 'https://audio.example.test/retry.mp3');
      expect(engine.loads.single.start, const Duration(seconds: 42));
    });
  });

  group('playing', () {
    test('reports one playback-start with how long it took', () async {
      await boot();

      engine.emitPhase(AudioPhase.buffering); // the stream is still filling
      await session.togglePlay();
      expect(engine.plays, 1);
      expect(metrics, isEmpty, reason: 'not audible yet');

      clock = clock.add(const Duration(milliseconds: 750));
      engine.emitPhase(AudioPhase.ready);
      expect(metrics, [(AudioMetric.playbackStart, 750)]);

      await session.togglePlay(); // pause
      await session.togglePlay(); // resume
      expect(metrics, hasLength(1), reason: 'a resume is not a new start');
    });

    test('a second press pauses', () async {
      await boot();
      await session.togglePlay();
      expect(session.playing, isTrue);
      await session.togglePlay();
      expect(engine.pauses, 1);
      expect(session.playing, isFalse);
    });

    test('a link about to lapse is replaced before it is played', () async {
      await boot();
      engine.emitPosition(const Duration(seconds: 20));
      clock = clock.add(const Duration(minutes: 4, seconds: 45));

      await session.togglePlay();

      expect(refreshes, 1);
      expect(engine.loads.last.url, 'https://audio.example.test/renewed-1.mp3');
      expect(engine.loads.last.start, const Duration(seconds: 20));
      expect(engine.plays, 1);
    });

    test('a link with time left is used as it is', () async {
      await boot();
      clock = clock.add(const Duration(minutes: 1));
      await session.togglePlay();
      expect(refreshes, 0);
      expect(engine.plays, 1);
    });

    test(
      'if the audio is gone when renewing, it says so and does not play',
      () async {
        await boot();
        refresh = () async => null;
        clock = clock.add(const Duration(minutes: 5));

        await session.togglePlay();

        expect(session.status, AudioStatus.failed);
        expect(session.error, 'Энэ бүлгийн дуу олдсонгүй.');
        expect(engine.plays, 0);
        expect(metrics, isEmpty, reason: 'not a player fault');
      },
    );

    test('if renewing is refused, the server\'s reason is shown', () async {
      await boot();
      refresh = () async =>
          throw const ApiFailure('Premium шаардлагатай', statusCode: 403);
      clock = clock.add(const Duration(minutes: 5));

      await session.togglePlay();

      expect(session.status, AudioStatus.failed);
      expect(session.error, 'Premium шаардлагатай');
      expect(engine.plays, 0);
    });

    test('a finished track plays again from the start', () async {
      await boot();
      await session.togglePlay();
      engine.setPlaying(false);
      engine.emitPhase(AudioPhase.completed);

      await session.togglePlay();

      expect(engine.seeks.last, Duration.zero);
      expect(engine.plays, 2);
    });
  });

  group('volume', () {
    test('muting silences and restores the server\'s default', () async {
      await boot(volume: 0.4);
      await session.toggleMute();
      expect(session.muted, isTrue);
      expect(engine.volumes.last, 0);
      await session.toggleMute();
      expect(session.muted, isFalse);
      expect(engine.volumes.last, 0.4);
    });

    test('a renewed link keeps the viewer\'s mute', () async {
      await boot(volume: 0.4);
      await session.toggleMute();
      clock = clock.add(const Duration(minutes: 5));
      await session.togglePlay();
      expect(engine.volumes.last, 0);
    });
  });

  group('metrics', () {
    Future<void> startPlaying() async {
      await session.togglePlay();
      engine.setPlaying(true);
      engine.emitPhase(AudioPhase.ready);
      metrics.clear();
    }

    test('a stall while playing is reported with its length', () async {
      await boot();
      await startPlaying();

      engine.emitPhase(AudioPhase.buffering);
      clock = clock.add(const Duration(milliseconds: 1800));
      engine.emitPhase(AudioPhase.ready);

      expect(metrics, [(AudioMetric.buffering, 1800)]);
    });

    test('a blip is not worth reporting', () async {
      await boot();
      await startPlaying();
      engine.emitPhase(AudioPhase.buffering);
      clock = clock.add(const Duration(milliseconds: 200));
      engine.emitPhase(AudioPhase.ready);
      expect(metrics, isEmpty);
    });

    test('stalls are not reported more than once every ten seconds', () async {
      await boot();
      await startPlaying();
      for (var i = 0; i < 3; i++) {
        engine.emitPhase(AudioPhase.buffering);
        clock = clock.add(const Duration(seconds: 1));
        engine.emitPhase(AudioPhase.ready);
        clock = clock.add(const Duration(seconds: 2));
      }
      expect(metrics, hasLength(1));

      clock = clock.add(const Duration(seconds: 10));
      engine.emitPhase(AudioPhase.buffering);
      clock = clock.add(const Duration(seconds: 1));
      engine.emitPhase(AudioPhase.ready);
      expect(metrics, hasLength(2));
    });

    test('buffering before playback begins is not a stall', () async {
      await boot();
      engine.emitPhase(AudioPhase.buffering);
      clock = clock.add(const Duration(seconds: 3));
      engine.emitPhase(AudioPhase.ready);
      expect(metrics, isEmpty);
    });
  });

  group('errors during playback', () {
    test('the first failure renews the link and carries on', () async {
      await boot();
      await session.togglePlay();
      engine.setPlaying(true);
      engine.emitPosition(const Duration(seconds: 90));
      metrics.clear();

      engine.emitError();
      await Future<void>.delayed(Duration.zero);

      expect(metrics, [(AudioMetric.playbackError, null)]);
      expect(refreshes, 1);
      expect(engine.loads.last.url, 'https://audio.example.test/renewed-1.mp3');
      expect(engine.loads.last.start, const Duration(seconds: 90));
      expect(engine.plays, 2, reason: 'playback resumed');
      expect(session.status, AudioStatus.ready);
    });

    test('a failure that keeps coming back stops instead of looping', () async {
      await boot();
      await session.togglePlay();
      engine.setPlaying(true);

      for (var i = 0; i < 4; i++) {
        engine.emitError();
        await Future<void>.delayed(Duration.zero);
      }

      expect(refreshes, lessThanOrEqualTo(2));
      expect(session.status, AudioStatus.failed);
      expect(
        metrics.where((m) => m.$1 == AudioMetric.playbackError).length,
        lessThanOrEqualTo(3),
        reason: 'error reports are capped',
      );
    });

    test('trying again earns new automatic attempts', () async {
      await boot();
      await session.togglePlay();
      engine.setPlaying(true);
      for (var i = 0; i < 4; i++) {
        engine.emitError();
        await Future<void>.delayed(Duration.zero);
      }
      expect(session.status, AudioStatus.failed);
      final before = refreshes;

      await session.togglePlay(); // a failed player offers retry
      expect(session.status, AudioStatus.ready);
      engine.setPlaying(true);
      engine.emitError();
      await Future<void>.delayed(Duration.zero);

      expect(
        refreshes,
        greaterThan(before + 1),
        reason: 'recovery works again',
      );
      expect(session.status, AudioStatus.ready);
    });
  });

  test('closing releases the player', () async {
    await boot();
    session.dispose();
    expect(engine.disposed, isTrue);
    engine.emitError();
    await Future<void>.delayed(Duration.zero);
    expect(refreshes, 0, reason: 'a closed session does nothing');
  });
}
