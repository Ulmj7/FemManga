import '../domain/profile_cosmetic.dart';
import '../domain/user_profile.dart';

/// Mock profile enrichment for the seeded chat users. Favorite and shelf
/// items reference shipped manga ids so covers resolve to bundled assets.
class MockProfiles {
  const MockProfiles._();

  static const _moonlit = ShelfItem(
    mangaId: 'moonlit-heir',
    title: 'Сарны ордны өв залгамжлагч',
    coverPath: 'assets/images/cover_moonlit_heir.png',
  );
  static const _exiled = ShelfItem(
    mangaId: 'exiled-queen',
    title: 'Гологдсон хатан',
    coverPath: 'assets/images/cover_exiled_queen.png',
  );
  static const _spring = ShelfItem(
    mangaId: 'spring-letter',
    title: 'Хаврын эхний захиа',
    coverPath: 'assets/images/cover_spring_letter.png',
  );
  static const _crown = ShelfItem(
    mangaId: 'golden-crown',
    title: 'Алтан титмийн нууц',
    coverPath: 'assets/images/cover_golden_crown.png',
  );

  static const profiles = <String, UserProfile>{
    'sarnai': UserProfile(
      userId: 'sarnai',
      stats: ProfileStats(reading: 12, favorites: 34, followers: 128),
      favorites: [_moonlit, _spring],
      shelf: [_moonlit, _spring, _crown],
      activity: [
        ReadingActivity(
          mangaId: 'moonlit-heir',
          title: 'Сарны ордны өв залгамжлагч',
          chapterLabel: '42-р бүлэг',
          progress: 0.7,
        ),
        ReadingActivity(
          mangaId: 'spring-letter',
          title: 'Хаврын эхний захиа',
          chapterLabel: '19-р бүлэг',
          progress: 0.4,
        ),
      ],
    ),
    'bat': UserProfile(
      userId: 'bat',
      stats: ProfileStats(reading: 8, favorites: 21, followers: 64),
      favorites: [_exiled, _crown],
      shelf: [_exiled, _crown],
      activity: [
        ReadingActivity(
          mangaId: 'exiled-queen',
          title: 'Гологдсон хатан',
          chapterLabel: '96-р бүлэг',
          progress: 0.9,
        ),
      ],
    ),
    'tuya': UserProfile(
      userId: 'tuya',
      stats: ProfileStats(reading: 15, favorites: 42, followers: 210),
      favorites: [_crown, _moonlit],
      shelf: [_crown, _moonlit, _exiled],
      activity: [
        ReadingActivity(
          mangaId: 'golden-crown',
          title: 'Алтан титмийн нууц',
          chapterLabel: '53-р бүлэг',
          progress: 0.55,
        ),
      ],
    ),
    'nomin': UserProfile(
      userId: 'nomin',
      stats: ProfileStats(reading: 20, favorites: 50, followers: 96),
      favorites: [_moonlit, _exiled],
      shelf: [_moonlit, _exiled, _spring],
      activity: [
        ReadingActivity(
          mangaId: 'moonlit-heir',
          title: 'Сарны ордны өв залгамжлагч',
          chapterLabel: '42-р бүлэг',
          progress: 1.0,
        ),
      ],
    ),
    'erdene': UserProfile(
      userId: 'erdene',
      stats: ProfileStats(reading: 6, favorites: 18, followers: 41),
      favorites: [_crown],
      shelf: [_crown, _exiled],
      activity: [
        ReadingActivity(
          mangaId: 'golden-crown',
          title: 'Алтан титмийн нууц',
          chapterLabel: '50-р бүлэг',
          progress: 0.3,
        ),
      ],
    ),
    'khulan': UserProfile(
      userId: 'khulan',
      stats: ProfileStats(reading: 11, favorites: 27, followers: 83),
      favorites: [_spring, _moonlit],
      shelf: [_spring, _crown],
      activity: [
        ReadingActivity(
          mangaId: 'spring-letter',
          title: 'Хаврын эхний захиа',
          chapterLabel: '19-р бүлэг',
          progress: 0.85,
        ),
      ],
    ),
    'temuulen': UserProfile(
      userId: 'temuulen',
      stats: ProfileStats(reading: 4, favorites: 9, followers: 22),
      favorites: [_exiled],
      shelf: [_exiled, _spring],
      activity: [],
    ),
    'you': UserProfile(
      userId: 'you',
      coins: 2500,
      initialLoadout: ProfileLoadout(avatarDecorationId: 'avatar.mad'),
      stats: ProfileStats(reading: 9, favorites: 25, followers: 57),
      favorites: [_moonlit, _crown],
      shelf: [_moonlit, _exiled, _spring, _crown],
      activity: [
        ReadingActivity(
          mangaId: 'moonlit-heir',
          title: 'Сарны ордны өв залгамжлагч',
          chapterLabel: '40-р бүлэг',
          progress: 0.6,
        ),
      ],
    ),
  };

  static UserProfile? find(String userId) => profiles[userId];
}
