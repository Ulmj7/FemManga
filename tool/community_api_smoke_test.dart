// Explicit read-only staging check of the community endpoints. It never signs
// in, and sends nothing that writes: no comment, reaction, reading position,
// audio metric or chat message.
//
//   flutter test --no-pub tool/community_api_smoke_test.dart
//
// Chat and reading history need an account, so anonymously they can only prove
// that the route exists and refuses as documented. Their success paths are
// covered by the fake-backend tests and need a Premium or staff test account.
import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/app_config.dart';
import 'package:dollsmanga_mobile_app/core/audio/reader_audio_api.dart';
import 'package:dollsmanga_mobile_app/core/comments/comment_models.dart';
import 'package:dollsmanga_mobile_app/core/comments/comments_api.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_api.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/core/network/api_json.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/chat_api.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_community.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_home_comments_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/api_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/reels/data/short_videos_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('public home comments selection parses live', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    addTearDown(() => client.close(force: true));
    final api = ApiHomeCommentsRepository(client);
    final first = await api.fetch();
    for (final note in first.items) {
      expect(note.id, isNotEmpty);
      expect(note.userId, isNotEmpty);
      expect(note.mangaId, isNotEmpty);
      expect(note.createdAt, isNotNull);
    }
    await api.fetch(limit: 50);
    if (first.nextCursor case final cursor?) {
      await api.fetch(cursor: cursor);
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  // One client per test: the catalogue repository closes the clients it is
  // given when it is disposed.
  Dio anonymous() {
    final client = createApiDio(AppConfig.apiBaseUrl);
    addTearDown(() => client.close(force: true));
    return client;
  }

  test('the audio switch parses live', () async {
    final client = anonymous();
    final api = ReaderAudioApi(public: client, optional: client);
    final enabled = await api.enabled();
    // ignore: avoid_print
    print('audio enabled on staging: $enabled');
  });

  test('chapter audio is null or well formed live', () async {
    final catalog = ApiMangaRepository(
      client: anonymous(),
      publicClient: anonymous(),
      authenticatedClient: anonymous(),
    );
    addTearDown(catalog.dispose);
    final client = anonymous();
    final api = ReaderAudioApi(public: client, optional: client);
    var asked = 0, withAudio = 0;
    for (final item in (await catalog.fetchAll()).take(3)) {
      for (final chapter in (await catalog.fetchDetail(item.id)).chapters) {
        final audio = await api.audio(chapter.id);
        asked++;
        if (audio == null) continue;
        withAudio++;
        expect(Uri.parse(audio.playbackUrl).scheme, 'https');
        expect(audio.expiresAt.isAfter(DateTime.now()), isTrue);
        expect(audio.defaultVolume, inInclusiveRange(0, 1));
      }
    }
    expect(asked, greaterThan(0));
    // A made-up chapter is a plain 404 with the server's own wording.
    await expectLater(
      api.audio('00000000-0000-4000-8000-000000000000'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
    );
    // ignore: avoid_print
    print('chapter audio: $asked chapters asked, $withAudio with audio');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the audio metric route is public and refuses an empty body', () async {
    // The route accepts any episode id and any valid event, so a real metric is
    // never sent here: an empty body is refused by validation and records nothing.
    await expectLater(
      sendApi(
        anonymous(),
        'POST',
        'episodes/00000000-0000-4000-8000-000000000000/audio/metrics',
        body: <String, Object>{},
        success: const {200, 204},
        messages: ApiMessages.audio,
      ),
      throwsA(
        isA<ApiFailure>()
            .having((e) => e.statusCode, 'status', 400)
            .having((e) => e.code, 'code', 'VALIDATION_ERROR'),
      ),
    );
  });

  test('comment threads parse live and keep the documented order', () async {
    final catalog = ApiMangaRepository(
      client: anonymous(),
      publicClient: anonymous(),
      authenticatedClient: anonymous(),
    );
    addTearDown(catalog.dispose);
    final client = anonymous();
    final comments = CommentsApi(reader: client, writer: client);
    var threads = 0, withComments = 0;

    // What the Swagger promises of every page: newest comment first, at most
    // two replies each with the oldest first, and a reply count that is the
    // total, never fewer than the preview.
    Future<void> check(CommentTarget target) async {
      final page = await comments.list(target, limit: 5);
      threads++;
      expect({for (final c in page.items) c.id}.length, page.items.length);
      for (final pair in page.items.indexed.skip(1)) {
        expect(
          pair.$2.createdAt.isAfter(page.items[pair.$1 - 1].createdAt),
          isFalse,
          reason: 'newest first',
        );
      }
      for (final comment in page.items) {
        withComments++;
        expect(comment.targetType, target.type);
        expect(comment.targetId, target.id);
        expect(comment.isReply, isFalse);
        expect(comment.replies.length, lessThanOrEqualTo(2));
        expect(
          comment.replyCount,
          greaterThanOrEqualTo(comment.replies.length),
        );
        for (final pair in comment.replies.indexed) {
          expect(pair.$2.parentId, comment.id);
          if (pair.$1 > 0) {
            expect(
              pair.$2.createdAt.isBefore(
                comment.replies[pair.$1 - 1].createdAt,
              ),
              isFalse,
              reason: 'oldest reply first',
            );
          }
        }
      }
      final parent = page.items.where((c) => c.replyCount > 0).firstOrNull;
      if (parent != null) {
        // The replies route pages on its own, oldest first: one reply at a time
        // must add up to the same list as one request for all of them.
        final all = await comments.replies(parent.id, limit: 50);
        expect(all.items.every((r) => r.parentId == parent.id), isTrue);
        expect(all.items.length, parent.replyCount.clamp(0, 50));
        expect(
          all.items.map((r) => r.id).take(parent.replies.length),
          parent.replies.map((r) => r.id),
          reason: 'the preview is the start of the list',
        );
        final walked = <String>[];
        String? cursor;
        for (var i = 0; i <= all.items.length; i++) {
          final one = await comments.replies(
            parent.id,
            cursor: cursor,
            limit: 1,
          );
          walked.addAll(one.items.map((r) => r.id));
          cursor = one.nextCursor;
          if (cursor == null) break;
        }
        expect(cursor, isNull, reason: 'the last page has no cursor');
        expect(walked, all.items.map((r) => r.id));
      }
    }

    for (final item in (await catalog.fetchAll()).take(3)) {
      await check(CommentTarget.series(item.id));
      for (final chapter in (await catalog.fetchDetail(item.id)).chapters) {
        await check(CommentTarget.episode(chapter.id));
      }
    }
    expect(threads, greaterThan(0));
    // ignore: avoid_print
    print('comment threads read: $threads, $withComments comments');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'writing, editing, deleting or hearting refuses an anonymous caller',
    () async {
      // The credential is checked before the body and the id, so nothing is written.
      final client = anonymous();
      final comments = CommentsApi(reader: client, writer: client);
      const id = '00000000-0000-4000-8000-000000000000';
      for (final write in <Future<Object?> Function()>[
        () => comments.create(
          target: const CommentTarget.series(id),
          content: 'x',
        ),
        () => comments.update(id, 'x'),
        () => comments.delete(id),
        () => comments.toggleHeart(id),
      ]) {
        await expectLater(
          write(),
          throwsA(
            isA<ApiFailure>()
                .having((e) => e.statusCode, 'status', 401)
                .having((e) => e.code, 'code', 'AUTH_REQUIRED'),
          ),
        );
      }
    },
  );

  test('history and chat refuse an anonymous caller as documented', () async {
    final client = anonymous();
    final history = ReadingHistoryApi(authenticated: client, optional: client);
    final chat = ChatApi(client: client);
    for (final call in <Future<Object?> Function()>[
      history.fetch,
      chat.rooms,
      () => chat.room(ChatCommunity.globalId),
      () => chat.messages(ChatCommunity.globalId),
      // Refused at the credential, before anything can be saved.
      () => chat.send(ChatCommunity.globalId, content: 'x'),
      () => chat.deleteMessage('3fa85f64-5717-4562-b3fc-2c963f66afa6'),
    ]) {
      await expectLater(
        call(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.statusCode, 'status', 401)
              .having((e) => e.code, 'code', 'AUTH_REQUIRED')
              .having((e) => e.message, 'message', isNotEmpty),
        ),
      );
    }
  });

  test('the short video feed is off or parses', () async {
    final api = ShortVideosApi(client: anonymous(), authenticated: anonymous());
    try {
      final page = await api.feed(limit: 3);
      expect(page.videos.length, lessThanOrEqualTo(3));
      for (final video in page.videos) {
        expect(video.playbackUrl, startsWith('http'));
        expect(video.hasLiked, isFalse, reason: 'a guest has liked nothing');
      }
      if (page.nextCursor case final cursor?) {
        await api.feed(cursor: cursor, limit: 3);
      }
      if (page.videos.isNotEmpty) {
        final one = await api.video(page.videos.first.id);
        expect(one.id, page.videos.first.id);
      }
    } on ApiFailure catch (e) {
      // Off on api-dev (2026-10-26): every request is refused before any
      // validation, so this is all an anonymous read can show.
      expect(e.statusCode, 503);
      expect(e.code, 'SHORT_VIDEO_DISABLED');
      await expectLater(
        api.video('11111111-1111-4111-8111-111111111111'),
        throwsA(
          isA<ApiFailure>().having(
            (e) => e.code,
            'code',
            'SHORT_VIDEO_DISABLED',
          ),
        ),
      );
      // Refused by the switch before anything is looked at, so no like is made.
      for (final call in [
        api.like,
        api.unlike,
        (String id) => api.view(id, watchedMs: 3000),
      ]) {
        await expectLater(
          call('11111111-1111-4111-8111-111111111111'),
          throwsA(
            isA<ApiFailure>().having(
              (e) => e.code,
              'code',
              'SHORT_VIDEO_DISABLED',
            ),
          ),
        );
      }
    }
  });
}
