import 'profile_cosmetic.dart';

/// What other people may see of a profile. The one place that decides, as
/// `PasswordPolicy` is for passwords: `ProfileView` resolves through it, so a
/// section cannot show more than these rules allow.
abstract final class ProfilePrivacy {
  /// The COIN balance belongs to its owner alone.
  static bool canSeeCoins({required bool isMe}) => isMe;

  /// The status the owner chose wins; the connection only fills in when they
  /// never chose one.
  static ProfilePresence presence(
    ProfilePresence? chosen, {
    required bool isOnline,
  }) =>
      chosen ??
      (isOnline ? ProfilePresence.active : ProfilePresence.disconnected);
}
