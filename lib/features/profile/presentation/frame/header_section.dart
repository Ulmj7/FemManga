import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/profile_cosmetic.dart';
import '../profile_effects.dart';
import 'profile_balances.dart';
import 'profile_section.dart';

/// The identity card: cover, decorated avatar, presence, name,
/// studio button, bio and membership date.
Widget? profileHeaderSection(
  BuildContext context,
  ProfileSectionContext profile,
) {
  final view = profile.view;
  return SliverToBoxAdapter(
    child: ProfileHeader(
      key: const ValueKey('profile-card'),
      userName: view.name,
      nickname: view.nickname,
      bio: view.bio,
      avatarPath: view.avatarPath,
      coverPath: view.coverArtwork,
      decorationId: view.loadout.avatarDecorationId,
      presence: view.presence,
      isMe: view.isMe,
      coins: view.coins,
      memberSince: view.memberSince,
      onPresenceChanged: profile.actions.changePresence,
      onCustomize: profile.actions.customize,
      avatarKey: profile.avatarKey,
    ),
  );
}

class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.userName,
    required this.nickname,
    required this.bio,
    required this.avatarPath,
    required this.coverPath,
    required this.decorationId,
    required this.presence,
    required this.isMe,
    required this.onCustomize,
    required this.onPresenceChanged,
    this.memberSince,
    this.avatarKey,
    this.coins,
  });

  static const avatarLeft = 16.0;
  static const decorationMargin = 22.0;

  /// The avatar circle sits inside its decoration margin, so text lines up
  /// with the circle — not the decoration box — for one straight left edge.
  /// The account sections below the header use the same edge.
  static const contentLeft = avatarLeft + decorationMargin;

  final String userName;
  final String? nickname;
  final String? bio;
  final String avatarPath;
  final String? coverPath;
  final String decorationId;
  final ProfilePresence presence;
  final bool isMe;

  /// The COIN balance; null when the viewer may not see it.
  final int? coins;

  /// When they registered in the app; null when unknown.
  final DateTime? memberSince;
  final GlobalKey? avatarKey;

  final VoidCallback? onCustomize;
  final ValueChanged<ProfilePresence>? onPresenceChanged;

  @override
  Widget build(BuildContext context) {
    const avatarSize = 108.0;
    const decorationMargin = ProfileHeader.decorationMargin;
    const avatarLeft = ProfileHeader.avatarLeft;
    const contentLeft = ProfileHeader.contentLeft;
    final coverHeight = (MediaQuery.sizeOf(context).height * .15)
        .clamp(108.0, 160.0)
        .toDouble();
    final decorationTop = coverHeight - avatarSize * .56 - decorationMargin;
    final overlapAreaHeight = decorationTop + avatarSize + decorationMargin * 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: overlapAreaHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                width: double.infinity,
                height: coverHeight,
                child: ProfileCover(assetPath: coverPath),
              ),
              Positioned(
                left: avatarLeft,
                top: decorationTop,
                child: Stack(
                  key: avatarKey,
                  clipBehavior: Clip.none,
                  children: [
                    ProfileAvatarDecoration(
                      key: const ValueKey('profile-avatar-decoration'),
                      assetPath: avatarPath,
                      fallbackLabel: userName,
                      decorationId: decorationId,
                      size: avatarSize,
                    ),
                    Positioned(
                      right: 14,
                      bottom: 14,
                      child: isMe && onPresenceChanged != null
                          ? PopupMenuButton<ProfilePresence>(
                              key: const ValueKey('profile-presence-button'),
                              tooltip: 'Төлөв: ${presence.label}',
                              onSelected: onPresenceChanged,
                              itemBuilder: (_) => [
                                for (final value in ProfilePresence.values)
                                  PopupMenuItem(
                                    value: value,
                                    child: Row(
                                      children: [
                                        _PresenceDot(value),
                                        const SizedBox(width: 12),
                                        Text(value.label),
                                      ],
                                    ),
                                  ),
                              ],
                              child: SizedBox.square(
                                dimension: 44,
                                child: Center(
                                  child: _PresenceDot(
                                    presence,
                                    key: const ValueKey('profile-presence-dot'),
                                  ),
                                ),
                              ),
                            )
                          : SizedBox.square(
                              dimension: 44,
                              child: Center(
                                child: _PresenceDot(
                                  presence,
                                  key: const ValueKey('profile-presence-dot'),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(contentLeft, 16, 16, 16),
          child: Text.rich(
            key: const ValueKey('profile-name-row'),
            TextSpan(
              children: [
                TextSpan(text: userName),
                if (nickname != null && nickname!.trim().isNotEmpty)
                  TextSpan(
                    text: '  @${nickname!.trim()}',
                    style: const TextStyle(
                      color: AppColors.goldLight,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
              ],
            ),
            softWrap: true,
            style: GoogleFonts.montserrat(
              color: AppColors.text,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
              height: 1.2,
            ),
          ),
        ),
        if (coins != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(contentLeft, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: ProfileBalances(coins: coins!),
              ),
            ),
          ),
        if (isMe && onCustomize != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(contentLeft, 0, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: FilledButton(
                  key: const ValueKey('profile-studio-button'),
                  onPressed: onCustomize,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.buttonText,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    textStyle: GoogleFonts.montserrat(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .2,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_outlined, size: 18),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Профайл тохируулах',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (bio != null && bio!.trim().isNotEmpty || isMe)
          Padding(
            padding: EdgeInsets.fromLTRB(
              contentLeft,
              18,
              16,
              memberSince == null ? 24 : 12,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Text(
                  bio == null || bio!.trim().isEmpty
                      ? 'Өөрийн тухайгаа нэмээрэй.'
                      : bio!.trim(),
                  key: const ValueKey('profile-bio-text'),
                  style: TextStyle(
                    color: bio == null || bio!.trim().isEmpty
                        ? AppColors.muted
                        : AppColors.text,
                    fontSize: 15,
                    height: 1.5,
                    fontStyle: bio == null || bio!.trim().isEmpty
                        ? FontStyle.italic
                        : FontStyle.normal,
                  ),
                ),
              ),
            ),
          )
        else
          const SizedBox(height: 24),
        if (memberSince != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(contentLeft, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Гишүүнчлэлийн хугацаа:',
                  key: ValueKey('profile-membership-label'),
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/elegant_white_profile_emblem.png',
                      key: const ValueKey('profile-membership-emblem'),
                      width: 18,
                      height: 18,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.verified_outlined,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${memberSince!.month}/${memberSince!.day}/${memberSince!.year}',
                      key: const ValueKey('profile-membership-date'),
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

extension _PresenceAppearance on ProfilePresence {
  String get label => switch (this) {
    ProfilePresence.active => 'Идэвхтэй',
    ProfilePresence.disconnected => 'Холбогдоогүй',
    ProfilePresence.unknown => 'Тодорхойгүй',
  };

  Color get color => switch (this) {
    ProfilePresence.active => const Color(0xFF2ECC71),
    ProfilePresence.disconnected => const Color(0xFFE5484D),
    ProfilePresence.unknown => const Color(0xFF475569),
  };
}

class _PresenceDot extends StatelessWidget {
  const _PresenceDot(this.presence, {super.key});

  final ProfilePresence presence;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: presence.color,
      border: Border.all(color: AppColors.background, width: 2),
    ),
  );
}
