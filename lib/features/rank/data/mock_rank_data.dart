import '../domain/rank_user.dart';

/// Local presentation data with the same density and points scale as the site.
/// Every avatar is bundled. This explicit test/demo fixture makes no requests;
/// runtime ranking is supplied by ApiRankRepository.
abstract final class MockRankData {
  static const _avatars = [
    'assets/images/comments/anu.jpg',
    'assets/images/comments/nomin.jpg',
    'assets/images/comments/saruul.jpg',
    'assets/images/cover_moonlit_heir.png',
    'assets/images/cover_spring_letter.png',
    'assets/images/cover_exiled_queen.png',
    'assets/images/cover_golden_crown.png',
  ];

  static const _entries = <(String, double, int)>[
    ('Hi', 2913.5, 18),
    ('Urngoo🫶🏻Louis', 2903.5, 18),
    ('Esuiujin', 2780.5, 17),
    ('anujin', 2638, 17),
    ('Huslnn', 2562.5, 17),
    ('Номин', 2498, 16),
    ('Сарнай', 2410.5, 16),
    ('moonlight', 2376, 16),
    ('Хулан', 2315.5, 15),
    ('Тэмүүлэн', 2264, 15),
    ('Anu', 2198.5, 15),
    ('Сондор', 2140, 14),
    ('Mika ✨', 2087.5, 14),
    ('Энхжин', 2036, 14),
    ('Саруул', 1985.5, 13),
    ('Nana', 1931, 13),
    ('Амин-Эрдэнэ', 1882.5, 13),
    ('Туяа', 1826, 12),
    ('reader.mn', 1774.5, 12),
    ('Марал', 1720, 12),
    ('Nara', 1684.5, 11),
    ('Болор', 1632, 11),
    ('Yuki', 1580.5, 11),
    ('Эгшиглэн', 1526, 10),
    ('Анука', 1475.5, 10),
    ('Эрдэнэ', 1423, 10),
    ('Sakura 🌸', 1371.5, 9),
    ('Нандин', 1320, 9),
    ('Tsuki', 1268.5, 9),
    ('Азжаргал', 1214, 8),
    ('Мишээл', 1162.5, 8),
    ('Manga lover', 1110, 8),
    ('Зулаа', 1068.5, 7),
    ('Hana', 1016, 7),
    ('Дөлгөөн', 974.5, 7),
    ('Оюука', 922, 6),
    ('Luna', 880.5, 6),
    ('Энэрэл', 838, 6),
    ('Кира', 786.5, 5),
    ('Nomio', 744, 5),
    ('Аялгуу', 702.5, 5),
    ('Хүслэн', 660, 4),
    ('Amy', 618.5, 4),
    ('Тэнүүн', 566, 4),
    ('Билгүүн', 524.5, 3),
    ('Shiro', 482, 3),
    ('Номуун', 430.5, 3),
    ('Тэмүжин', 378, 2),
    ('Sora', 326.5, 2),
    ('Одко', 284, 2),
  ];

  static final users = List<RankUser>.unmodifiable([
    for (final entry in _entries.indexed)
      RankUser(
        id: 'rank-${entry.$1 + 1}',
        name: entry.$2.$1,
        points: entry.$2.$2,
        level: entry.$2.$3,
        rank: entry.$1 + 1,
        avatarAsset: _avatars[entry.$1 % _avatars.length],
      ),
  ]);
}
