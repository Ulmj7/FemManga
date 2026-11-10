abstract final class ChatRoutes {
  static const chat = '/chat';
  static const threadSegment = 'thread/:id';
  static const communitySegment = 'community/:id';
  static const infoSegment = 'info';
  static const membersSegment = 'members';
  static const mediaSegment = 'media';
  static const nicknamesSegment = 'nicknames';
  static const searchSegment = 'search';

  static String thread(String tabPath, String conversationId) =>
      '$tabPath/thread/${Uri.encodeComponent(conversationId)}';

  static String community(String tabPath, String communityId) =>
      '$tabPath/community/${Uri.encodeComponent(communityId)}';

  /// [location] is a thread or community location.
  static String info(String location) => '$location/$infoSegment';
  static String members(String location) => '$location/$membersSegment';
  static String media(String location) => '$location/$mediaSegment';
  static String nicknames(String location) => '$location/$nicknamesSegment';
  static String search(String location) => '$location/$searchSegment';
}
