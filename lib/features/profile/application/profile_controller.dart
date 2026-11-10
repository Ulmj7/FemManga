import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local_state.dart';
import '../data/mock_profile_repository.dart';
import '../domain/profile_cosmetic.dart';
import '../domain/profile_frame.dart';
import '../domain/profile_repository.dart';

enum CosmeticActionResult {
  purchased,
  equipped,
  insufficientCoins,
  invalidSelection,
}

/// Owns the local prototype economy and its backend-ready transaction rules.
/// A server implementation can later replace these mutations without changing
/// the profile UI.
class ProfileController extends ChangeNotifier {
  ProfileController(this._localState) {
    _restore();
  }

  static const _storageKey = 'profile.customization.v1';

  final LocalState _localState;
  final Map<String, ProfileUserState> _states = {};

  ProfileUserState stateFor(
    String userId, {
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) =>
      _states[userId] ??
      ProfileUserState(
        coins: initialCoins,
        ownedIds: {...initialLoadout.equippedIds},
        loadout: initialLoadout,
      );

  void setAvatarPath({
    required String userId,
    required String avatarPath,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    _states[userId] = current.copyWith(avatarPath: avatarPath);
    _persist();
  }

  void setCoverPath({
    required String userId,
    required String coverPath,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    _states[userId] = current.copyWith(coverPath: coverPath);
    _persist();
  }

  void setPresence({
    required String userId,
    required ProfilePresence presence,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    _states[userId] = current.copyWith(presence: presence);
    _persist();
  }

  void setProfileDetails({
    required String userId,
    required String name,
    required String nickname,
    required String bio,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    _states[userId] = current.copyWith(
      name: cleanName,
      nickname: nickname.trim(),
      bio: bio.trim(),
    );
    _persist();
  }

  /// Saves [userId]'s own profile layout: which sections, in what order.
  void setFrame({
    required String userId,
    required ProfileFrame frame,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    _states[userId] = current.copyWith(frame: frame);
    _persist();
  }

  CosmeticActionResult purchaseAndEquip({
    required String userId,
    required ProfileCosmetic cosmetic,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    return applyCustomization(
      userId: userId,
      draft: current.copyWith(loadout: current.loadout.equip(cosmetic)),
      catalog: [cosmetic],
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
  }

  /// Commits the whole draft once; failed validation never changes any slot.
  CosmeticActionResult applyCustomization({
    required String userId,
    required ProfileUserState draft,
    required Iterable<ProfileCosmetic> catalog,
    int initialCoins = 0,
    ProfileLoadout initialLoadout = const ProfileLoadout(),
  }) {
    final current = stateFor(
      userId,
      initialCoins: initialCoins,
      initialLoadout: initialLoadout,
    );
    final cost = current.costToEquip(draft.loadout, catalog);
    if (cost == null || (draft.name != null && draft.name!.trim().isEmpty)) {
      return CosmeticActionResult.invalidSelection;
    }
    if (current.coins < cost) {
      return CosmeticActionResult.insufficientCoins;
    }
    // Balance and ownership always come from current state, never the draft.
    _states[userId] = current.copyWith(
      coins: current.coins - cost,
      ownedIds: {...current.ownedIds, ...draft.loadout.equippedIds},
      loadout: draft.loadout,
      name: draft.name?.trim(),
      nickname: draft.nickname?.trim(),
      bio: draft.bio?.trim(),
      avatarPath: draft.avatarPath,
      coverPath: draft.coverPath,
    );
    _persist();
    return cost > 0
        ? CosmeticActionResult.purchased
        : CosmeticActionResult.equipped;
  }

  void _restore() {
    final rawUsers = _localState.feature(_storageKey)['users'];
    if (rawUsers is! Map) return;
    for (final entry in rawUsers.entries) {
      if (entry.key is! String || entry.value is! Map) continue;
      final json = Map<String, Object?>.from(entry.value as Map);
      final loadoutRaw = json['equipped'];
      final loadout = loadoutRaw is Map
          ? ProfileLoadout.fromJson(Map<String, Object?>.from(loadoutRaw))
          : const ProfileLoadout();
      _states[entry.key as String] = ProfileUserState(
        // ponytail: 'points' is the pre-COIN key; drop it once no device holds one.
        coins: ((json['coins'] ?? json['points']) as num?)?.toInt() ?? 0,
        ownedIds: {
          ...?((json['owned'] as List?)?.whereType<String>()),
          ...loadout.equippedIds,
        },
        loadout: loadout,
        avatarPath: json['avatarPath'] as String?,
        coverPath: json['coverPath'] as String?,
        presence: ProfilePresence.values
            .where((value) => value.name == json['presence'])
            .firstOrNull,
        name: json['name'] as String?,
        nickname: json['nickname'] as String?,
        bio: json['bio'] as String?,
        frame: json['frame'] is Map
            ? ProfileFrame.fromJson(
                Map<String, Object?>.from(json['frame'] as Map),
              )
            : null,
      );
    }
  }

  void _persist() {
    _localState.setFeature(_storageKey, {
      'users': {
        for (final entry in _states.entries)
          entry.key: {
            'coins': entry.value.coins,
            'owned': entry.value.ownedIds.toList()..sort(),
            'equipped': entry.value.loadout.toJson(),
            'avatarPath': ?entry.value.avatarPath,
            'coverPath': ?entry.value.coverPath,
            'presence': ?entry.value.presence?.name,
            'name': ?entry.value.name,
            'nickname': ?entry.value.nickname,
            'bio': ?entry.value.bio,
            'frame': ?entry.value.frame?.toJson(),
          },
      },
    });
    notifyListeners();
  }
}

/// Profile records and the cosmetic shop. Defaults to the bundled mock data;
/// bootstrap overrides it once the backend serves profiles.
final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => const MockProfileRepository(),
);

final profileControllerProvider = Provider<ProfileController>((ref) {
  final controller = ProfileController(ref.read(localStateProvider));
  ref.onDispose(controller.dispose);
  return controller;
});

/// Auth composition seam. The prototype defaults to its seeded local user;
/// production bootstrap overrides this from the active session/repository.
final currentProfileUserIdProvider = Provider<String>((ref) => 'you');
