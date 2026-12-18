import '../data/profile_cosmetic_catalog.dart';
import '../domain/profile_cosmetic.dart';
import '../domain/profile_frame.dart';
import '../domain/profile_privacy.dart';
import '../domain/user_profile.dart';

/// Everything one profile shows, resolved once from the account, the profile
/// record and the user's saved customization. Frame sections — and any other
/// UI — render from this instead of re-deriving it. What the viewer may not
/// see is dropped here, per [ProfilePrivacy], so no section can leak it.
class ProfileView {
  const ProfileView({
    required this.userId,
    required this.isMe,
    required this.name,
    required this.nickname,
    required this.bio,
    required this.avatarPath,
    required this.coverPath,
    required this.presence,
    required this.loadout,
    required this.frame,
    required this.profile,
    this.coins,
    this.memberSince,
  });

  factory ProfileView.resolve({
    required String userId,
    required bool isMe,
    required String accountName,
    required String? accountBio,
    required String accountAvatarPath,
    required bool isOnline,
    required UserProfile? profile,
    required ProfileUserState state,
    DateTime? accountMemberSince,
    bool authoritativeAccount = false,
    bool includeAccountSections = false,
  }) {
    final seesCoins = ProfilePrivacy.canSeeCoins(isMe: isMe);
    final frame = state.frame ?? profile?.frame ?? ProfileFrame.standard;
    return ProfileView(
      userId: userId,
      isMe: isMe,
      name: authoritativeAccount ? accountName : state.name ?? accountName,
      nickname: state.nickname,
      bio: state.bio ?? accountBio,
      avatarPath: authoritativeAccount
          ? accountAvatarPath
          : state.avatarPath ?? accountAvatarPath,
      coverPath: state.coverPath,
      presence: ProfilePrivacy.presence(state.presence, isOnline: isOnline),
      loadout: state.loadout,
      frame: includeAccountSections
          ? ProfileFrame([
              ...frame.sections.where(
                (s) =>
                    !const {'account', 'bookmarks', 'history'}.contains(s.type),
              ),
              const ProfileFrameSection('account'),
              const ProfileFrameSection('bookmarks'),
              const ProfileFrameSection('history'),
            ])
          : frame,
      // The record carries the starting balance too, so it is redacted as well.
      profile: seesCoins ? profile : profile?.withoutCoins(),
      coins: seesCoins ? state.coins : null,
      memberSince: accountMemberSince,
    );
  }

  final String userId;
  final bool isMe;
  final String name;
  final String? nickname;
  final String? bio;
  final String avatarPath;

  /// The background image they uploaded; null shows the plain default colour.
  final String? coverPath;
  String? get coverArtwork =>
      ProfileCosmeticCatalog.backgroundPath(loadout.profileBackgroundId) ??
      coverPath;
  final ProfilePresence presence;

  /// When they registered in the app; null when unknown.
  final DateTime? memberSince;
  final ProfileLoadout loadout;
  final ProfileFrame frame;

  /// The COIN balance, which only its owner may see; null for every other
  /// viewer.
  final int? coins;

  /// Stats, shelf and activity for sections that show them; null when the
  /// user has no profile record.
  final UserProfile? profile;
}
