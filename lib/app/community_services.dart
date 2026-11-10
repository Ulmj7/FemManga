import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/audio/reader_audio_api.dart';
import '../core/audio/reader_audio_service.dart';
import '../core/comments/comments_api.dart';
import '../core/comments/comments_service.dart';
import '../core/history/reading_history_api.dart';
import '../core/history/reading_history_sync.dart';
import '../core/local_state.dart';
import '../features/chat/data/api_chat_repository.dart';
import '../features/chat/data/chat_api.dart';
import '../features/reels/application/short_video_feed.dart';
import '../features/reels/data/short_videos_api.dart';

/// The server-backed services around reading: reading history, chapter audio,
/// comments, chat and the Reel tab's short videos.
///
/// Each of these was built against the API behind a provider that holds `null`
/// until something supplies it, and null means "offline": history stays on the
/// device, the catalogue's own audio plays, comments live only in the session.
/// This is what supplies them, and what keeps them on the signed-in account.
///
/// Three clients are used, as the API asks for them:
///  * [optional] sends the bearer when signed in. Reads whose answer depends on
///    the viewer (comments, a chapter's audio, saving a position) use it.
///  * [authenticated] requires the bearer: writes, history, chat.
///  * [public] never sends one: the audio flag and audio metrics.
class CommunityServices {
  CommunityServices._({
    this.comments,
    this.history,
    this.audio,
    this.chat,
    this.videos,
  });

  /// [content] connects comments, history and audio. They refer to series and
  /// chapters by the server's ids, so the bundled demo catalogue must not use
  /// them. [chat] connects the chat API.
  factory CommunityServices.connect({
    required Dio optional,
    required Dio authenticated,
    required Dio public,
    required LocalState local,
    required String? Function() currentUserId,
    required bool content,
    required bool chat,
    Uri? webOrigin,
  }) => CommunityServices._(
    comments: content
        ? CommentsService(
            api: CommentsApi(
              reader: optional,
              writer: authenticated,
              currentUserId: currentUserId,
            ),
            currentUserId: currentUserId,
          )
        : null,
    history: content
        ? (ReadingHistorySync(
            api: ReadingHistoryApi(
              authenticated: authenticated,
              optional: optional,
              currentUserId: currentUserId,
            ),
            local: local,
          )..attachLifecycle())
        : null,
    audio: content
        ? ReaderAudioService(
            api: ReaderAudioApi(public: public, optional: optional),
          )
        : null,
    videos: content
        ? ShortVideoFeed(
            ShortVideosApi(
              client: optional,
              authenticated: authenticated,
              currentUserId: currentUserId,
            ),
          )
        : null,
    chat: chat
        ? ApiChatRepository(
            api: ChatApi(
              client: authenticated,
              webOrigin: webOrigin,
              currentUserId: currentUserId,
            ),
            currentUserId: currentUserId,
          )
        : null,
  );

  final CommentsService? comments;
  final ReadingHistorySync? history;
  final ReaderAudioService? audio;

  /// The Reel tab's server videos and likes.
  final ShortVideoFeed? videos;
  final ApiChatRepository? chat;

  /// Keeps every service on the signed-in account. Call it at start and
  /// whenever the session changes: a different account (or none) sees nothing
  /// the previous one loaded, and reading history is queued under its owner.
  void bindUser(String? userId) {
    comments?.bindUser(userId);
    chat?.bindUser(userId);
    // Audio is shaped by entitlement (ownership, premium, age).
    audio?.reset();
    history?.bindUser(userId);
    videos?.bindUser(userId);
    // Where this account stopped on another device, for a device that has no
    // position of its own yet.
    if (userId != null) unawaited(history?.pull());
  }

  /// `null` provides keep the offline behavior of a service that is not
  /// connected, which is also what the providers hold by default.
  List<Override> get overrides => [
    commentsServiceProvider.overrideWithValue(comments),
    readingHistoryProvider.overrideWithValue(history),
    readerAudioServiceProvider.overrideWithValue(audio),
    shortVideoFeedProvider.overrideWithValue(videos),
  ];

  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    comments?.dispose();
    history?.dispose();
    audio?.dispose();
    videos?.dispose();
    chat?.dispose();
  }
}
