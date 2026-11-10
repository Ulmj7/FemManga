import '../../../../core/catalog.dart';
import '../../domain/chat_community.dart';

/// The name and picture a community shows.
class CommunityLook {
  const CommunityLook(this.title, this.cover);

  final String title;
  final MediaRef? cover;
}

/// Decides how a room looks.
///
/// The catalogue names a series' room and supplies its cover, as it always has,
/// so the room reads the same here as on Home and Detail. A room the catalogue
/// does not know (the server's unified room, or a series that is not loaded)
/// falls back to what the source said about it. Without any of that a live room
/// is simply a community; the id is only a last resort for demo data, where it
/// is a readable slug rather than a UUID.
CommunityLook communityLook(
  ChatCommunity community,
  MangaDetailData? manga, {
  required bool live,
}) {
  final thumbnail = community.thumbnailUrl;
  return CommunityLook(
    manga?.title ??
        community.title ??
        (community.isGlobal
            ? 'Нэгдсэн чат'
            : live
            ? 'Коммунити'
            : community.mangaId),
    manga?.cover ??
        (thumbnail == null ? null : MediaRef(thumbnail, asset: false)),
  );
}
