import '../domain/chat_conversation.dart';
import '../domain/chat_community.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/chat_user.dart';

/// Chat with nothing in it. Mirrors `EmptyMangaRepository`; the app now uses
/// [ApiChatRepository] when mock data is disabled, so this remains for tests
/// and for any build that wants an inert chat tab.
class EmptyChatRepository implements ChatRepository {
  const EmptyChatRepository();

  @override
  String get currentUserId => 'you';

  @override
  bool get supportsGroups => false;

  @override
  List<ChatUser> users() => const [];

  @override
  ChatUser? findUser(String id) => null;

  @override
  List<ChatConversation> conversations() => const [];

  @override
  ChatConversation? findConversation(String id) => null;

  @override
  List<ChatCommunity> communities() => const [];

  @override
  ChatCommunity? findCommunity(String id) => null;

  @override
  List<ChatMessage> messages(String conversationId) => const [];

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToId,
  }) async {}

  @override
  void updateMessage(ChatMessage message) {}

  @override
  Future<ChatConversation> ensureGroup({
    required List<String> memberIds,
    required String title,
  }) async => ChatConversation(
    id: 'empty',
    title: title,
    memberIds: memberIds,
    updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );
}
