/// Reader leaderboard entry. Points are independent of manga ranks and COIN.
class RankUser {
  const RankUser({
    required this.id,
    required this.name,
    required this.points,
    required this.level,
    required this.avatarAsset,
    this.rank,
  });

  final String id;
  final String name;
  final double points;
  final int level;
  final int? rank;
  final String avatarAsset;

  int get displayedPoints => points.floor();

  static const guest = RankUser(
    id: '',
    name: 'Зочин',
    points: 0,
    level: 0,
    avatarAsset: 'assets/images/cover_moonlit_heir.png',
  );
}
