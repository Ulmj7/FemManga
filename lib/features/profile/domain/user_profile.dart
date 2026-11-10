import 'profile_cosmetic.dart';
import 'profile_frame.dart';

/// Profile display data. Backend seam: resolved from [ChatUser] plus this
/// mock enrichment until the backend serves profiles.
class ProfileStats {
  const ProfileStats({
    required this.reading,
    required this.favorites,
    required this.followers,
  });

  final int reading;
  final int favorites;
  final int followers;
}

class ShelfItem {
  const ShelfItem({
    required this.mangaId,
    required this.title,
    required this.coverPath,
  });

  final String mangaId;
  final String title;

  /// Local asset path; rendered with the shared core [Cover] widget.
  final String coverPath;
}

class ReadingActivity {
  const ReadingActivity({
    required this.mangaId,
    required this.title,
    required this.chapterLabel,
    required this.progress,
  });

  final String mangaId;
  final String title;
  final String chapterLabel;

  /// 0..1
  final double progress;
}

class UserProfile {
  const UserProfile({
    required this.userId,
    required this.stats,
    this.favorites = const [],
    this.shelf = const [],
    this.activity = const [],
    this.coins = 0,
    this.initialLoadout = const ProfileLoadout(),
    this.frame = ProfileFrame.standard,
  });

  final String userId;
  final ProfileStats stats;
  final List<ShelfItem> favorites;
  final List<ShelfItem> shelf;
  final List<ReadingActivity> activity;

  /// Starting COIN balance, until their saved state holds the live one.
  // shortcut: connect the authenticated wallet when payments ship.
  final int coins;
  final ProfileLoadout initialLoadout;

  /// Their profile layout, until they rearrange it.
  final ProfileFrame frame;

  /// This record as anyone but its owner may see it: without the COIN balance.
  UserProfile withoutCoins() => UserProfile(
    userId: userId,
    stats: stats,
    favorites: favorites,
    shelf: shelf,
    activity: activity,
    initialLoadout: initialLoadout,
    frame: frame,
  );
}
