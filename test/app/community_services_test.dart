import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/community_services.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_service.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_models.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_service.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_sync.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/live_chat.dart';
import 'package:dollsmanga_mobile_app/features/reels/application/short_video_feed.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/chat_fixtures.dart';
import '../helpers/community_harness.dart';
import '../helpers/pump_dolls_app.dart';

const _episode = ApiHarness.episodeA;
const _series = ApiHarness.seriesA;
const _target = CommentTarget.episode(_episode);

/// What the composition root promises: each service gets the client the API
/// asks for, follows the signed-in account, and is left alone by the demo
/// catalogue.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ApiHarness h;
  late LocalState local;

  Future<CommunityServices> connect({
    bool content = true,
    bool chat = true,
    bool signedIn = true,
  }) async {
    h = ApiHarness(signedIn: signedIn);
    addTearDown(h.dispose);
    await h.start();
    local = LocalState(InMemoryStorage());
    await local.restore();
    addTearDown(local.dispose);
    final services = CommunityServices.connect(
      optional: h.reader,
      authenticated: h.writer,
      public: h.public,
      local: local,
      currentUserId: () => h.accountId,
      content: content,
      chat: chat,
      webOrigin: Uri.parse('https://web.example.test'),
    );
    addTearDown(services.dispose);
    return services;
  }

  ReadingCheckpoint position(String chapter, double progress) =>
      ReadingCheckpoint(
        mangaId: _series,
        chapterId: chapter,
        pageId: 'p1',
        pageIndex: 0,
        relativeOffset: progress,
        updatedAt: DateTime.utc(2026, 10, 24, 9),
        progress: progress,
      );

  group('what is connected', () {
    test('the live catalogue gets comments, history, audio and chat', () async {
      final services = await connect();
      expect(services.comments, isNotNull);
      expect(services.history, isNotNull);
      expect(services.audio, isNotNull);
      expect(services.chat, isNotNull);
      expect(services.videos, isNotNull);
    });

    test('the demo catalogue keeps its server-id services offline', () async {
      final services = await connect(content: false);
      expect(services.comments, isNull);
      expect(services.history, isNull);
      expect(services.audio, isNull);
      expect(services.videos, isNull);
      // Chat has its own switch: its rooms do not depend on the catalogue.
      expect(services.chat, isNotNull);
    });

    test('mock chat leaves no chat service', () async {
      final services = await connect(chat: false);
      expect(services.chat, isNull);
      expect(services.comments, isNotNull);
    });

    test(
      'the providers hold the services, or null for the offline kind',
      () async {
        final live = await connect();
        final connected = ProviderContainer(overrides: live.overrides);
        addTearDown(connected.dispose);
        expect(connected.read(commentsServiceProvider), same(live.comments));
        expect(connected.read(readingHistoryProvider), same(live.history));
        expect(connected.read(readerAudioServiceProvider), same(live.audio));
        expect(connected.read(shortVideoFeedProvider), same(live.videos));

        final demo = await connect(content: false);
        final offline = ProviderContainer(overrides: demo.overrides);
        addTearDown(offline.dispose);
        expect(offline.read(commentsServiceProvider), isNull);
        expect(offline.read(readingHistoryProvider), isNull);
        expect(offline.read(readerAudioServiceProvider), isNull);
        expect(offline.read(shortVideoFeedProvider), isNull);
      },
    );
  });

  test(
    'the video feed follows the account and likes with the required client',
    () async {
      final services = await connect();
      services.bindUser(h.accountId);
      h.on(
        'GET',
        'short-videos/feed',
        (_) => successReply({
          'videos': [
            {
              'id': '11111111-1111-4111-8111-111111111111',
              'playbackUrl': 'https://cdn.example.com/1.mp4',
              'series': {'id': _series, 'title': 'Манга'},
            },
          ],
          'nextCursor': null,
        }),
      );
      h.on(
        'PUT',
        'short-videos/11111111-1111-4111-8111-111111111111/like',
        (_) => successReply({
          'videoId': '11111111-1111-4111-8111-111111111111',
          'hasLiked': true,
          'likeCount': 1,
        }),
      );

      await services.videos!.ensureLoaded();
      await services.videos!.setLiked(
        '11111111-1111-4111-8111-111111111111',
        true,
      );

      expect(services.videos!.videos.single.hasLiked, isTrue);
      expect(
        h.bearer(h.calls('GET', 'short-videos/feed').single),
        startsWith('Bearer '),
      );
      services.bindUser('another-account');
      expect(services.videos!.videos, isEmpty);
      expect(services.videos!.status, ShortVideoFeedStatus.idle);
    },
  );

  group('comments', () {
    test(
      'read with the optional client and write with the required one',
      () async {
        final services = await connect();
        h.on(
          'GET',
          'comments',
          (_) => successReply({
            'comments': [commentJson()],
            'nextCursor': null,
          }),
        );
        h.on(
          'POST',
          'comments',
          (_) => successReply(commentJson(id: 'new'), status: 201),
        );
        services.bindUser(h.accountId);

        await services.comments!.load(_target);
        await services.comments!.post(_target, 'Сайн байна уу');

        expect(
          h.bearer(h.calls('GET', 'comments').single),
          startsWith('Bearer '),
        );
        expect(
          h.bearer(h.calls('POST', 'comments').single),
          startsWith('Bearer '),
        );
        expect(services.comments!.thread(_target).comments.first.id, 'new');
      },
    );

    test(
      'can still be read signed out, because a token is optional there',
      () async {
        final services = await connect(signedIn: false);
        h.on(
          'GET',
          'comments',
          (_) => successReply({
            'comments': [commentJson()],
            'nextCursor': null,
          }),
        );
        services.bindUser(null);

        await services.comments!.load(_target);

        expect(h.bearer(h.calls('GET', 'comments').single), isNull);
        expect(services.comments!.thread(_target).status, CommentLoad.ready);
      },
    );

    test('belong to the account: a different one sees none of them', () async {
      final services = await connect();
      h.on(
        'GET',
        'comments',
        (_) => successReply({
          'comments': [commentJson()],
          'nextCursor': null,
        }),
      );
      services.bindUser(h.accountId);
      await services.comments!.load(_target);
      expect(services.comments!.peek(_target), isNotNull);

      services.bindUser('another-account');

      expect(services.comments!.peek(_target), isNull);
    });
  });

  group('reading history', () {
    test('is read back for the account as soon as it is bound', () async {
      final services = await connect();
      h.on(
        'GET',
        'user/history',
        (_) => jsonReply([
          {
            'episodeId': _episode,
            'seriesId': _series,
            'progress': 40,
            'readAt': '2026-10-20T00:00:00Z',
          },
        ]),
      );

      services.bindUser(h.accountId);
      await pumpEventQueue();

      final request = h.calls('GET', 'user/history').single;
      expect(h.bearer(request), startsWith('Bearer '));
      expect(services.history!.serverEntries.single.progress, 40);
      expect(
        services.history!.remoteCheckpointFor(_series)!.chapterId,
        _episode,
      );
    });

    test('sends what was really read, under the account', () async {
      final services = await connect();
      h.on('GET', 'user/history', (_) => jsonReply([]));
      h.on('POST', 'user/history', (_) => jsonReply({'message': 'ok'}));
      services.bindUser(h.accountId);
      await pumpEventQueue();

      local.checkpoint(position(_episode, .5));
      await services.history!.flush();

      final post = h.calls('POST', 'user/history').single;
      expect(post.data, {'episodeId': _episode, 'progress': 50});
      expect(h.bearer(post), startsWith('Bearer '));
    });

    test('does not report 100 just because a chapter was opened', () async {
      final services = await connect();
      h.on('GET', 'user/history', (_) => jsonReply([]));
      h.on('POST', 'user/history', (_) => jsonReply({'message': 'ok'}));
      services.bindUser(h.accountId);
      await pumpEventQueue();

      local.checkpoint(position(_episode, 0));
      await services.history!.flush();

      expect(h.calls('POST', 'user/history').single.data['progress'], 0);
    });

    test('stops sending once signed out', () async {
      final services = await connect();
      h.on('GET', 'user/history', (_) => jsonReply([]));
      h.on('POST', 'user/history', (_) => jsonReply({'message': 'ok'}));
      services.bindUser(h.accountId);
      await pumpEventQueue();

      await h.auth.auth.logout();
      services.bindUser(null);
      local.checkpoint(position(_episode, .5));
      await services.history!.flush();

      expect(h.calls('POST', 'user/history'), isEmpty);
      // Not read back for nobody either.
      expect(h.calls('GET', 'user/history'), hasLength(1));
    });
  });

  group('chapter audio', () {
    test(
      'the on/off flag and the metrics are public, the audio itself is not',
      () async {
        final services = await connect();
        h.on(
          'GET',
          'episodes/audio-config',
          (_) => successReply({'enabled': true}),
        );
        h.on(
          'GET',
          'episodes/$_episode/audio',
          (_) => successReply({'audio': null}),
        );
        h.on(
          'POST',
          'episodes/$_episode/audio/metrics',
          (_) => ResponseBody.fromString('', 204),
        );
        services.bindUser(h.accountId);
        final audio = services.audio!;

        await audio.ensureConfig();
        await audio.load(_episode);
        audio.report(_episode, AudioMetric.playbackStart, durationMs: 1200);
        await pumpEventQueue();

        expect(audio.enabled, isTrue);
        expect(
          h.bearer(h.calls('GET', 'episodes/audio-config').single),
          isNull,
        );
        expect(
          h.bearer(h.calls('GET', 'episodes/$_episode/audio').single),
          startsWith('Bearer '),
        );
        expect(
          h.bearer(h.calls('POST', 'episodes/$_episode/audio/metrics').single),
          isNull,
        );
      },
    );

    test('is asked for again after the account changes', () async {
      final services = await connect();
      h.on(
        'GET',
        'episodes/audio-config',
        (_) => successReply({'enabled': true}),
      );
      services.bindUser(h.accountId);
      await services.audio!.ensureConfig();
      expect(services.audio!.enabled, isTrue);

      services.bindUser('another-account');

      expect(services.audio!.enabled, isNull);
    });
  });

  group('chat', () {
    test(
      'needs the account: rooms are read with the required client',
      () async {
        final services = await connect();
        h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
        services.bindUser(h.accountId);

        await services.chat!.loadRooms();

        expect(
          h.bearer(h.calls('GET', 'chat/series').single),
          startsWith('Bearer '),
        );
        expect(services.chat!.communities().single.id, _series);
      },
    );

    test('is not asked while signed out', () async {
      final services = await connect(signedIn: false);
      services.bindUser(null);

      await services.chat!.loadRooms();

      expect(h.requests, isEmpty);
      expect(services.chat!.roomsStatus, ChatLoad.failed);
    });

    test('belongs to the account: a different one sees none of it', () async {
      final services = await connect();
      h.on('GET', 'chat/series', (_) => successReply([roomJson()]));
      services.bindUser(h.accountId);
      await services.chat!.loadRooms();

      services.bindUser('another-account');

      expect(services.chat!.communities(), isEmpty);
      expect(services.chat!.roomsStatus, ChatLoad.idle);
    });
  });

  test('every service can be shut down', () async {
    final services = await connect();
    services.dispose();
    // The harness teardown disposes it again; that must be harmless.
  });
}
