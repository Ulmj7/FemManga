import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_community.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/community_look.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const manga = MangaDetailData(
    id: 's1',
    title: 'Каталогийн нэр',
    cover: MediaRef('https://img.example.test/cover.png', asset: false),
  );

  test('the catalogue names and pictures a series\' room', () {
    const room = ChatCommunity(
      id: 's1',
      mangaId: 's1',
      title: 'Серверийн нэр',
      thumbnailUrl: 'https://web.example.test/images/room.png',
    );

    final look = communityLook(room, manga, live: true);

    expect(look.title, 'Каталогийн нэр');
    expect(look.cover!.location, 'https://img.example.test/cover.png');
  });

  test('a room the catalogue does not know uses what the server said', () {
    const room = ChatCommunity(
      id: 's2',
      mangaId: 's2',
      title: 'Серверийн нэр',
      thumbnailUrl: 'https://web.example.test/images/room.png',
    );

    final look = communityLook(room, null, live: true);

    expect(look.title, 'Серверийн нэр');
    expect(look.cover!.location, 'https://web.example.test/images/room.png');
    expect(look.cover!.asset, isFalse);
  });

  test('the unified room has its own name', () {
    const room = ChatCommunity(id: ChatCommunity.globalId, mangaId: 'global');
    expect(communityLook(room, null, live: true).title, 'Нэгдсэн чат');
    expect(communityLook(room, null, live: false).title, 'Нэгдсэн чат');
  });

  test('a live room with no name is a community, never a bare id', () {
    const room = ChatCommunity(id: 's3', mangaId: 's3');
    final look = communityLook(room, null, live: true);
    expect(look.title, 'Коммунити');
    expect(look.cover, isNull);
  });

  test('demo data falls back to its readable slug', () {
    const room = ChatCommunity(id: 'community-x', mangaId: 'x');
    expect(communityLook(room, null, live: false).title, 'x');
  });
}
