import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat_conversation.dart';
import 'chat_community.dart';
import 'chat_message.dart';
import 'chat_user.dart';

/// Backend seam for chat: an in-memory mock ([MockChatRepository]) or the chat
/// API ([ApiChatRepository]), chosen at `bootstrap.dart`.
///
/// Reads are synchronous because screens build from what is already held. A
/// repository whose content arrives from a server also implements [LiveChat],
/// which is how screens ask it to load and learn how that went.
abstract interface class ChatRepository {
  /// The signed-in user.
  String get currentUserId;

  /// Whether private group conversations exist. The chat API documents only
  /// community rooms, so a server-backed chat has none.
  bool get supportsGroups;

  List<ChatUser> users();
  ChatUser? findUser(String id);
  List<ChatConversation> conversations();
  ChatConversation? findConversation(String id);
  List<ChatCommunity> communities();
  ChatCommunity? findCommunity(String id);
  List<ChatMessage> messages(String conversationId);

  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToId,
  });

  void updateMessage(ChatMessage message);

  /// Returns the existing group with exactly [memberIds], or creates one.
  /// Used by profiles to open a chat with another user (group-only MVP).
  Future<ChatConversation> ensureGroup({
    required List<String> memberIds,
    required String title,
  });
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => throw UnimplementedError('Override at startup'),
);

/// The composition root bridges a real signed-in account into existing
/// presentation components without coupling chat to authentication internals.
final currentAccountChatUserProvider = Provider<ChatUser?>((ref) => null);
