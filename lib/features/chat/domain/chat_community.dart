/// A manhwa's community room.
///
/// Deliberately thin: the title and cover art are **not** stored here. They are
/// read from the shared catalogue (`core/catalog.dart`) at render time, keyed
/// by [mangaId], so chat never duplicates catalogue data and never has to
/// import the manga feature (see the module boundary rules in `Process.md` §5).
/// [title] and [thumbnailUrl] only name a room the catalogue cannot, such as
/// the server's unified room.
///
/// Kept separate from `ChatConversation` on purpose: a conversation is a
/// private group with a member roster, a community is public, manhwa-keyed and
/// gated on a subscription.
class ChatCommunity {
  const ChatCommunity({
    required this.id,
    required this.mangaId,
    this.memberCount,
    this.isPremium = true,
    this.title,
    this.thumbnailUrl,
  });

  /// The id the server gives its unified room, which belongs to no series.
  static const globalId = 'global';

  /// Also the key into `ChatRepository.messages`.
  final String id;

  /// Catalogue id, resolved through `catalogProvider`.
  final String mangaId;

  /// Display count only — communities are public, so there is no roster. Null
  /// until the count is known.
  final int? memberCount;

  /// Community rooms are a paid feature; see `core/entitlements.dart`. A room
  /// the server has already let the viewer into is not marked premium again:
  /// the server decides access, not the client.
  final bool isPremium;

  /// The room's own name, when the source supplies one.
  final String? title;

  /// Absolute URL of the room's picture, when the source supplies one.
  final String? thumbnailUrl;

  bool get isGlobal => id == globalId;
}
