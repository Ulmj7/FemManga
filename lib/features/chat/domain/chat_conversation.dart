/// A group conversation. MVP is group-only: every conversation has
/// two or more members and a shared title.
class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.title,
    required this.memberIds,
    this.coverPath,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final List<String> memberIds;
  final String? coverPath;
  final DateTime updatedAt;
}
