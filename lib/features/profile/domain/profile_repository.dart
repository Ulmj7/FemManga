import 'profile_cosmetic.dart';
import 'user_profile.dart';

/// Backend seam for profiles: each user's profile record (stats, shelf,
/// frame…) and the cosmetic shop. Bundled mock data today
/// ([MockProfileRepository]); an API-backed implementation overrides
/// `profileRepositoryProvider` in `bootstrap.dart` with zero UI changes.
abstract interface class ProfileRepository {
  /// [userId]'s profile record, or null when they have none.
  UserProfile? findProfile(String userId);

  /// Everything the cosmetic shop sells, in display order.
  List<ProfileCosmetic> cosmetics();
}
