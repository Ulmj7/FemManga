import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/audio/audio_engine.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_panel.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_service.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/fake_audio_engine.dart';

class _Memory implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

const _manga = MangaDetailData(
  id: 'test',
  title: 'Test manga',
  chapters: [
    ChapterSummary(
      id: 'free',
      number: 1,
      access: ChapterAccess.free,
      pages: [
        ChapterPage(
          'page1',
          MediaRef('missing-test-only.png'),
          aspectRatio: .5,
        ),
        ChapterPage(
          'page2',
          MediaRef('missing-test-only-2.png'),
          aspectRatio: .5,
        ),
      ],
    ),
  ],
);

Map<String, dynamic> _audio({
  int seconds = 300,
  String name = 'one',
  bool loop = true,
  double volume = 0.4,
}) => {
  'assetId': '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  'version': 1,
  'durationSeconds': 120,
  'sizeBytes': 1000,
  'mimeType': 'audio/mpeg',
  'loop': loop,
  'defaultVolume': volume,
  'playbackUrl': 'https://audio.example.test/$name.mp3?sig=secret',
  'expiresAt': DateTime.now()
      .toUtc()
      .add(Duration(seconds: seconds))
      .toIso8601String(),
};

void main() {
  late ApiHarness h;
  late FakeAudioEngine engine;
  late ReaderAudioService service;

  Future<void> mount(
    WidgetTester tester,
    void Function(ApiHarness h) routes,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    h = ApiHarness();
    await drive(tester, h.start());
    routes(h);
    engine = FakeAudioEngine();
    service = ReaderAudioService(
      api: ReaderAudioApi(public: h.public, optional: h.reader),
    );
    addTearDown(() {
      service.dispose();
      h.dispose();
    });
    final store = LocalState(_Memory());
    await store.restore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(
            const LocalCatalog(manga: [_manga]),
          ),
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          readerAudioServiceProvider.overrideWithValue(service),
          audioEngineFactoryProvider.overrideWithValue(() => engine),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(390, 844), disableAnimations: true),
            child: ReaderScreen(mangaId: 'test', chapterId: 'free'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder button() => find.byKey(const ValueKey('reader-audio-button'));
  String tooltip(WidgetTester tester) => tester
      .widget<IconButton>(
        find.descendant(of: button(), matching: find.byType(IconButton)),
      )
      .tooltip!;

  void flag(ApiHarness h, bool enabled) => h.on(
    'GET',
    'episodes/audio-config',
    (_) => successReply({'enabled': enabled}),
  );

  testWidgets('with the server flag off there are no audio controls at all', (
    tester,
  ) async {
    await mount(tester, (h) {
      flag(h, false);
      h.on(
        'GET',
        'episodes/free/audio',
        (_) => successReply({'audio': _audio()}),
      );
    });

    expect(button(), findsNothing);
    expect(h.calls('GET', 'episodes/free/audio'), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chapter without audio says so and opens nothing', (
    tester,
  ) async {
    await mount(tester, (h) {
      flag(h, true);
      h.on('GET', 'episodes/free/audio', (_) => successReply({'audio': null}));
    });

    expect(button(), findsOneWidget);
    expect(tooltip(tester), 'Энэ бүлэгт дуу байхгүй');
    await tester.tap(button());
    await tester.pumpAndSettle();

    expect(find.text('Одоогоор дуу байхгүй.'), findsOneWidget);
    expect(find.byType(ReaderAudioPanel), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refusal is explained in the server\'s words', (tester) async {
    await mount(tester, (h) {
      flag(h, true);
      h.on(
        'GET',
        'episodes/free/audio',
        (_) => errorReply(403, 'Premium эрх шаардлагатай'),
      );
    });

    await tester.tap(button());
    await tester.pumpAndSettle();

    expect(find.text('Premium эрх шаардлагатай'), findsOneWidget);
    expect(find.byType(ReaderAudioPanel), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'audio opens with the server\'s loop and volume, and plays on request',
    (tester) async {
      await mount(tester, (h) {
        flag(h, true);
        h.on(
          'GET',
          'episodes/free/audio',
          (_) => successReply({'audio': _audio(loop: true, volume: 0.4)}),
        );
        h.on(
          'POST',
          'episodes/free/audio/metrics',
          (_) => jsonReply(null, status: 204),
        );
      });
      expect(tooltip(tester), 'Арын дуу тоглоогүй');

      await tester.tap(button());
      await tester.pumpAndSettle();

      expect(find.byType(ReaderAudioPanel), findsOneWidget);
      expect(
        engine.loads.single.url,
        'https://audio.example.test/one.mp3?sig=secret',
      );
      expect(engine.loops, [true]);
      expect(engine.volumes, [0.4]);
      expect(engine.plays, 0, reason: 'nothing plays until asked');
      expect(find.text('0:00:00 / 0:03:00'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reader-audio-play')));
      await tester.pumpAndSettle();

      expect(engine.plays, 1);
      final metric =
          h.calls('POST', 'episodes/free/audio/metrics').single.data as Map;
      expect(metric['event'], 'playback-start');
      expect(metric['durationMs'], inInclusiveRange(0, 120000));
      expect(tooltip(tester), 'Арын дуу тоглож байна');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('closing the panel stops the sound and the icon', (tester) async {
    await mount(tester, (h) {
      flag(h, true);
      h.on(
        'GET',
        'episodes/free/audio',
        (_) => successReply({'audio': _audio()}),
      );
      h.on(
        'POST',
        'episodes/free/audio/metrics',
        (_) => jsonReply(null, status: 204),
      );
    });
    await tester.tap(button());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reader-audio-play')));
    await tester.pumpAndSettle();
    expect(tooltip(tester), 'Арын дуу тоглож байна');

    await tester.tapAt(const Offset(195, 40));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderAudioPanel), findsNothing);
    expect(engine.disposed, isTrue);
    expect(tooltip(tester), 'Арын дуу тоглоогүй');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the panel never opens with a link that is about to lapse', (
    tester,
  ) async {
    var requests = 0;
    await mount(tester, (h) {
      flag(h, true);
      h.on('GET', 'episodes/free/audio', (_) {
        requests++;
        // The first answer, fetched ahead of time, is nearly out of time.
        return successReply({
          'audio': _audio(
            seconds: requests == 1 ? 10 : 300,
            name: 'link$requests',
          ),
        });
      });
      h.on(
        'POST',
        'episodes/free/audio/metrics',
        (_) => jsonReply(null, status: 204),
      );
    });
    expect(requests, 1);

    await tester.tap(button());
    await tester.pumpAndSettle();

    expect(requests, 2, reason: 'a fresh link was requested on opening');
    expect(engine.loads.single.url, contains('/link2.mp3'));
    await tester.tap(find.byKey(const ValueKey('reader-audio-play')));
    await tester.pumpAndSettle();
    expect(requests, 2, reason: 'the fresh link needs no second renewal');
    expect(engine.plays, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the signed link is never shown to the viewer', (tester) async {
    await mount(tester, (h) {
      flag(h, true);
      h.on(
        'GET',
        'episodes/free/audio',
        (_) => successReply({'audio': _audio()}),
      );
    });
    await tester.tap(button());
    await tester.pumpAndSettle();

    expect(find.textContaining('sig=secret'), findsNothing);
    expect(find.textContaining('audio.example.test'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
