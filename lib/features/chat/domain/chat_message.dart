enum MessageStatus { sent, delivered, read }

enum AttachmentKind { image, video }

/// A photo or video shared in a message. [path] is the image itself, or the
/// poster frame of a video.
class ChatAttachment {
  const ChatAttachment(this.path, {this.kind = AttachmentKind.image});

  final String path;
  final AttachmentKind kind;

  bool get isVideo => kind == AttachmentKind.video;
}

/// What a server says about the message a reply answers. It stands in for that
/// message when it is not among those loaded, such as one on an older page.
class ChatReplyPreview {
  const ChatReplyPreview({this.senderName, this.text});

  final String? senderName;
  final String? text;
}

/// A single group-chat message. Immutable; the store appends new instances.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.status = MessageStatus.sent,
    this.replyToId,
    this.replyPreview,
    this.reactions = const {},
    this.attachments = const [],
  });

  final String id;
  final String conversationId;
  final String senderId;

  /// May be empty when the message is only media.
  final String text;
  final DateTime sentAt;
  final MessageStatus status;
  final String? replyToId;
  final ChatReplyPreview? replyPreview;
  final Map<String, Set<String>> reactions;
  final List<ChatAttachment> attachments;

  ChatMessage copyWith({
    MessageStatus? status,
    String? replyToId,
    Map<String, Set<String>>? reactions,
  }) => ChatMessage(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    text: text,
    sentAt: sentAt,
    status: status ?? this.status,
    replyToId: replyToId ?? this.replyToId,
    replyPreview: replyPreview,
    reactions: reactions ?? this.reactions,
    attachments: attachments,
  );
}
