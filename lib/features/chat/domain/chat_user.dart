/// A chat user. Mock users live in `data/mock_chat_repository.dart`;
/// the backend will supply these later. Backend seam: [ChatRepository].
class ChatUser {
  const ChatUser({
    required this.id,
    required this.name,
    required this.avatarPath,
    this.bio,
    this.isOnline = false,
    this.memberSince,
  });

  final String id;
  final String name;

  /// Local asset path (bundled cover art reused as avatar art).
  final String avatarPath;
  final String? bio;
  final bool isOnline;

  /// When they registered in the app; null when unknown.
  final DateTime? memberSince;
}
