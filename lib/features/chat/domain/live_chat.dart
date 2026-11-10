import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import 'chat_message.dart';
import 'chat_repository.dart';

enum ChatLoad { idle, loading, ready, failed }

/// What a screen shows for one room's history. Mutated only by the
/// [LiveChat] that owns it.
class RoomHistory {
  /// [ChatLoad.failed] only while nothing is held: a refresh that fails keeps
  /// what is on screen and reports through [error].
  ChatLoad status = ChatLoad.idle;

  /// The last load that failed, cleared by the next that succeeds.
  ApiFailure? error;

  bool loadingOlder = false;
  ApiFailure? olderError;

  /// Where the next older page starts; `null` once the beginning is reached.
  String? nextCursor;

  bool get hasMore => nextCursor != null;
}

/// A chat whose rooms and messages are served asynchronously. Screens call the
/// `ensure…` methods while building, and read the state they leave behind.
abstract interface class LiveChat implements Listenable {
  ChatLoad get roomsStatus;

  /// The last attempt to list rooms that failed, cleared by the next success.
  ApiFailure? get roomsError;

  /// Safe to call while building: the request starts after the frame.
  void ensureRooms();
  Future<void> loadRooms();

  RoomHistory history(String roomId);

  /// Safe to call while building. Loads the room and its latest messages once.
  void ensureRoom(String roomId);

  /// Loads the room and its latest messages again, keeping what is on screen.
  Future<void> loadRoom(String roomId);

  /// Requests the page of messages before the oldest one held.
  Future<void> loadOlder(String roomId);

  /// A message to [roomId] is on its way, so another must wait.
  bool isSending(String roomId);

  /// Whether the viewer may delete [message]: their own.
  bool canDelete(ChatMessage message);

  Future<void> deleteMessage(ChatMessage message);
}

/// Whether a send that failed may nevertheless have been saved: no answer
/// arrived, or a gateway failed. A 503 from chat itself means chat is switched
/// off, so nothing was saved. Sending again then could post the message twice.
bool sendMayHaveSucceeded(ApiFailure failure) =>
    failure.outcomeUnknown && !failure.isUnavailable;

/// The live side of [chatRepositoryProvider], or `null` when chat is a mock.
final liveChatProvider = Provider<LiveChat?>((ref) {
  final repository = ref.watch(chatRepositoryProvider);
  return repository is LiveChat ? repository as LiveChat : null;
});
