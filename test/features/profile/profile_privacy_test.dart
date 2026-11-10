import 'package:dollsmanga_mobile_app/features/profile/application/profile_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_privacy.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

ProfileView _resolve({
  required bool isMe,
  ProfilePresence? chosen,
  bool isOnline = true,
}) => ProfileView.resolve(
  userId: 'sarnai',
  isMe: isMe,
  accountName: 'Сарнай',
  accountBio: null,
  accountAvatarPath: 'assets/images/cover_spring_letter.png',
  isOnline: isOnline,
  // The record's `coins` is the starting balance; the state's is the live one.
  profile: const UserProfile(
    userId: 'sarnai',
    stats: ProfileStats(reading: 0, favorites: 0, followers: 0),
    coins: 2500,
  ),
  state: ProfileUserState(
    coins: 1280,
    ownedIds: const {},
    loadout: const ProfileLoadout(),
    presence: chosen,
  ),
);

void main() {
  group('ProfilePrivacy', () {
    test('the COIN balance is visible to its owner alone', () {
      expect(ProfilePrivacy.canSeeCoins(isMe: true), isTrue);
      expect(ProfilePrivacy.canSeeCoins(isMe: false), isFalse);
    });

    test('the status the owner chose wins over the connection', () {
      for (final isOnline in [true, false]) {
        for (final chosen in ProfilePresence.values) {
          expect(ProfilePrivacy.presence(chosen, isOnline: isOnline), chosen);
        }
      }
    });

    test('without a chosen status the connection decides', () {
      expect(
        ProfilePrivacy.presence(null, isOnline: true),
        ProfilePresence.active,
      );
      expect(
        ProfilePrivacy.presence(null, isOnline: false),
        ProfilePresence.disconnected,
      );
    });
  });

  group('ProfileView', () {
    test('carries the balance only for the owner', () {
      expect(_resolve(isMe: true).coins, 1280);
      expect(_resolve(isMe: false).coins, isNull);
    });

    test('redacts the raw profile record too, not just the view\'s coins', () {
      expect(_resolve(isMe: true).profile!.coins, 2500);
      expect(_resolve(isMe: false).profile!.coins, 0);
    });

    test('shows the status its owner chose, not the connection', () {
      final view = _resolve(
        isMe: false,
        chosen: ProfilePresence.disconnected,
        isOnline: true,
      );
      expect(view.presence, ProfilePresence.disconnected);
    });
  });
}
