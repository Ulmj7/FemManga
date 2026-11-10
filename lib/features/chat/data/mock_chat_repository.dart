import '../domain/chat_conversation.dart';
import '../domain/chat_community.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/chat_user.dart';

/// In-memory mock chat backend. Seeded users, groups and history mirror the
/// `MockMangaRepository.items` pattern: static const data, mutable message
/// lists, no persistence. Realtime simulation lives in [ChatController].
class MockChatRepository implements ChatRepository {
  MockChatRepository();

  @override
  String get currentUserId => 'you';

  @override
  bool get supportsGroups => true;

  static final seedUsers = <ChatUser>[
    ChatUser(
      id: 'you',
      name: 'Та',
      avatarPath: 'assets/images/cover_moonlit_heir.png',
      bio: 'Манга уншигч',
      isOnline: true,
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'sarnai',
      name: 'Сарнай',
      avatarPath: 'assets/images/cover_spring_letter.png',
      bio: 'Romance & school мангад дуртай',
      isOnline: true,
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'bat',
      name: 'Бат',
      avatarPath: 'assets/images/cover_exiled_queen.png',
      bio: 'Action, adventure уншина',
      isOnline: true,
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'tuya',
      name: 'Туяа',
      avatarPath: 'assets/images/cover_golden_crown.png',
      bio: 'Historical drama фэн',
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'nomin',
      name: 'Номин',
      avatarPath: 'assets/images/cover_moonlit_heir.png',
      bio: 'Fantasy ертөнцөд төөрсөн',
      isOnline: true,
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'erdene',
      name: 'Эрдэнэ',
      avatarPath: 'assets/images/cover_exiled_queen.png',
      bio: 'Mystery задлагч',
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'khulan',
      name: 'Хулан',
      avatarPath: 'assets/images/cover_spring_letter.png',
      bio: 'Comedy & romance',
      isOnline: true,
      memberSince: DateTime.utc(2025, 11, 27),
    ),
    ChatUser(
      id: 'temuulen',
      name: 'Тэмүүлэн',
      avatarPath: 'assets/images/cover_golden_crown.png',
      bio: 'Шинэ бүлэг ангуучлагч',
      memberSince: DateTime.utc(2025, 11, 27),
    ),
  ];

  static final _seedTime = DateTime.utc(2026, 9, 18, 12);

  static final seedConversations = <ChatConversation>[
    ChatConversation(
      id: 'fantasy-club',
      title: 'Fantasy Клуб',
      memberIds: ['you', 'sarnai', 'nomin', 'bat'],
      coverPath: 'assets/images/cover_moonlit_heir.png',
      updatedAt: _seedTime,
    ),
    ChatConversation(
      id: 'weekly-releases',
      title: '7 хоногийн шинэ бүлгүүд',
      memberIds: ['you', 'tuya', 'erdene', 'khulan', 'temuulen'],
      coverPath: 'assets/images/cover_golden_crown.png',
      updatedAt: _seedTime,
    ),
    ChatConversation(
      id: 'romance-corner',
      title: 'Romance булан',
      memberIds: ['you', 'sarnai', 'khulan'],
      coverPath: 'assets/images/cover_spring_letter.png',
      updatedAt: _seedTime,
    ),
  ];

  static const seedCommunities = <ChatCommunity>[
    ChatCommunity(
      id: 'community-moonlit-heir',
      mangaId: 'moonlit-heir',
      memberCount: 12480,
    ),
    ChatCommunity(
      id: 'community-exiled-queen',
      mangaId: 'exiled-queen',
      memberCount: 9860,
    ),
    ChatCommunity(
      id: 'community-spring-letter',
      mangaId: 'spring-letter',
      memberCount: 4207,
    ),
    ChatCommunity(
      id: 'community-golden-crown',
      mangaId: 'golden-crown',
      memberCount: 7310,
    ),
    ChatCommunity(
      id: 'community-cloud-guardian',
      mangaId: 'cloud-guardian',
      memberCount: 6140,
    ),
    ChatCommunity(
      id: 'community-time-whisper',
      mangaId: 'time-whisper',
      memberCount: 3840,
    ),
    ChatCommunity(
      id: 'community-shadow-city',
      mangaId: 'shadow-city',
      memberCount: 2910,
    ),
    ChatCommunity(
      id: 'community-starlit-promise',
      mangaId: 'starlit-promise',
      memberCount: 5260,
    ),
    ChatCommunity(
      id: 'community-azure-dragon',
      mangaId: 'azure-dragon',
      memberCount: 8420,
    ),
    ChatCommunity(
      id: 'community-lovely-neighbor',
      mangaId: 'lovely-neighbor',
      memberCount: 2180,
    ),
    ChatCommunity(
      id: 'community-silver-song',
      mangaId: 'silver-song',
      memberCount: 1940,
    ),
    ChatCommunity(
      id: 'community-royal-chef',
      mangaId: 'royal-chef',
      memberCount: 3370,
    ),
  ];

  final Map<String, List<ChatMessage>> _messages = {
    'fantasy-club': [
      ChatMessage(
        id: 'fantasy-club-m1',
        conversationId: 'fantasy-club',
        senderId: 'sarnai',
        text: 'Сарны ордны өв залгамжлагчийн шинэ бүлэг гарсан байна!',
        sentAt: DateTime.utc(2026, 9, 18, 11, 42),
        status: MessageStatus.read,
      ),
      ChatMessage(
        id: 'fantasy-club-m2',
        conversationId: 'fantasy-club',
        senderId: 'nomin',
        text: '42-р бүлэг үнэхээр гоё болсон. Зургийн чанар гайхалтай.',
        sentAt: DateTime.utc(2026, 9, 18, 11, 47),
        status: MessageStatus.read,
      ),
      ChatMessage(
        id: 'fantasy-club-m3',
        conversationId: 'fantasy-club',
        senderId: 'bat',
        text: 'Харин би Гологдсон хатны эргэн ирэлтийг хүлээж байна',
        sentAt: DateTime.utc(2026, 9, 18, 11, 55),
        status: MessageStatus.delivered,
      ),
    ],
    'weekly-releases': [
      ChatMessage(
        id: 'weekly-releases-m1',
        conversationId: 'weekly-releases',
        senderId: 'tuya',
        text: 'Энэ 7 хоногт 5 шинэ бүлэг нэмэгдсэн байна шүү',
        sentAt: DateTime.utc(2026, 9, 18, 10, 5),
        status: MessageStatus.read,
      ),
      ChatMessage(
        id: 'weekly-releases-m2',
        conversationId: 'weekly-releases',
        senderId: 'erdene',
        text: 'Алтан титмийн нууцын 53-р бүлгийг уншсан уу?',
        sentAt: DateTime.utc(2026, 9, 18, 10, 20),
        status: MessageStatus.delivered,
      ),
    ],
    'romance-corner': [
      ChatMessage(
        id: 'romance-corner-m1',
        conversationId: 'romance-corner',
        senderId: 'khulan',
        text: 'Хаврын эхний захиа-г уншаад уйлчихлаа',
        sentAt: DateTime.utc(2026, 9, 17, 21, 30),
        status: MessageStatus.read,
      ),
    ],
    'community-moonlit-heir': [
      ChatMessage(
        id: 'community-moonlit-heir-media1',
        conversationId: 'community-moonlit-heir',
        senderId: 'bat',
        text: 'Хамгийн дуртай хуудас маань энэ',
        sentAt: DateTime.utc(2026, 9, 18, 11, 20),
        status: MessageStatus.read,
        attachments: [ChatAttachment('assets/images/home/manga-cover-1.webp')],
      ),
      ChatMessage(
        id: 'community-moonlit-heir-media2',
        conversationId: 'community-moonlit-heir',
        senderId: 'khulan',
        text: 'Шинэ бүлгийн трейлер',
        sentAt: DateTime.utc(2026, 9, 18, 11, 34),
        status: MessageStatus.read,
        attachments: [
          ChatAttachment(
            'assets/images/weekly_top/manga2.webp',
            kind: AttachmentKind.video,
          ),
        ],
      ),
      ChatMessage(
        id: 'community-moonlit-heir-media3',
        conversationId: 'community-moonlit-heir',
        senderId: 'tuya',
        text: 'Fan art цуглуулга',
        sentAt: DateTime.utc(2026, 9, 18, 11, 48),
        status: MessageStatus.read,
        attachments: [
          ChatAttachment('assets/images/home/manga-cover-3.webp'),
          ChatAttachment('assets/images/weekly_top/manga4.webp'),
        ],
      ),
      ChatMessage(
        id: 'community-moonlit-heir-m1',
        conversationId: 'community-moonlit-heir',
        senderId: 'sarnai',
        text: 'Дараагийн бүлэг хэзээ гарах бол?',
        sentAt: DateTime.utc(2026, 9, 18, 12, 10),
        status: MessageStatus.read,
      ),
      ChatMessage(
        id: 'community-moonlit-heir-m2',
        conversationId: 'community-moonlit-heir',
        senderId: 'nomin',
        text: 'Зохиолын энэ хэсэг хамгийн сонирхолтой боллоо.',
        sentAt: DateTime.utc(2026, 9, 18, 12, 16),
        status: MessageStatus.delivered,
      ),
    ],
  };

  int _sendCounter = 0;

  @override
  List<ChatUser> users() => seedUsers;

  @override
  ChatUser? findUser(String id) {
    for (final user in seedUsers) {
      if (user.id == id) return user;
    }
    return null;
  }

  @override
  List<ChatConversation> conversations() => [...seedConversations, ..._created];

  @override
  ChatConversation? findConversation(String id) {
    for (final conversation in conversations()) {
      if (conversation.id == id) return conversation;
    }
    return null;
  }

  @override
  List<ChatCommunity> communities() => seedCommunities;

  @override
  ChatCommunity? findCommunity(String id) {
    for (final community in seedCommunities) {
      if (community.id == id) return community;
    }
    return null;
  }

  @override
  List<ChatMessage> messages(String conversationId) =>
      List.unmodifiable(_messages[conversationId] ?? const <ChatMessage>[]);

  /// Appends [message] built by the caller (controller owns simulation).
  void append(ChatMessage message) {
    (_messages[message.conversationId] ??= []).add(message);
  }

  @override
  void updateMessage(ChatMessage message) {
    final messages = _messages[message.conversationId];
    final index = messages?.indexWhere((item) => item.id == message.id) ?? -1;
    if (index >= 0) messages![index] = message;
  }

  String nextMessageId(String conversationId) =>
      '$conversationId-local-${_sendCounter++}';

  @override
  Future<ChatConversation> ensureGroup({
    required List<String> memberIds,
    required String title,
  }) async {
    final wanted = {...memberIds};
    for (final conversation in seedConversations) {
      if (wanted.length == conversation.memberIds.length &&
          wanted.containsAll(conversation.memberIds)) {
        return conversation;
      }
    }
    final created = ChatConversation(
      id: 'group-${seedConversations.length + _created.length}',
      title: title,
      memberIds: List.of(memberIds),
      updatedAt: DateTime.now(),
    );
    _created.add(created);
    _messages[created.id] = [];
    return created;
  }

  final List<ChatConversation> _created = [];

  List<ChatConversation> get createdGroups => List.unmodifiable(_created);

  @override
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToId,
  }) async {
    append(
      ChatMessage(
        id: nextMessageId(conversationId),
        conversationId: conversationId,
        senderId: senderId,
        text: text,
        sentAt: DateTime.now(),
        replyToId: replyToId,
      ),
    );
  }
}
