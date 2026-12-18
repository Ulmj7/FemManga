import 'profile_frame.dart';

enum ProfileCosmeticType {
  avatarDecoration,
  nameplate,
  profileFrame,
  profileEffect,
  profileBackground,
}

enum ProfilePresence { active, disconnected, unknown }

class ProfileCosmetic {
  const ProfileCosmetic({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    required this.price,
  });

  final String id;
  final ProfileCosmeticType type;
  final String name;
  final String description;
  final int price;
}

class ProfileLoadout {
  const ProfileLoadout({
    this.avatarDecorationId = 'avatar.none',
    this.nameplateId = 'nameplate.none',
    this.profileFrameId = 'frame.none',
    this.profileEffectId = 'effect.none',
    this.profileBackgroundId = 'background.none',
  });

  final String avatarDecorationId;
  final String nameplateId;
  final String profileFrameId;
  final String profileEffectId;
  final String profileBackgroundId;

  Set<String> get equippedIds => {
    avatarDecorationId,
    nameplateId,
    profileFrameId,
    profileEffectId,
    profileBackgroundId,
  };

  String idFor(ProfileCosmeticType type) => switch (type) {
    ProfileCosmeticType.avatarDecoration => avatarDecorationId,
    ProfileCosmeticType.nameplate => nameplateId,
    ProfileCosmeticType.profileFrame => profileFrameId,
    ProfileCosmeticType.profileEffect => profileEffectId,
    ProfileCosmeticType.profileBackground => profileBackgroundId,
  };

  ProfileLoadout equip(ProfileCosmetic cosmetic) => ProfileLoadout(
    avatarDecorationId: cosmetic.type == ProfileCosmeticType.avatarDecoration
        ? cosmetic.id
        : avatarDecorationId,
    nameplateId: cosmetic.type == ProfileCosmeticType.nameplate
        ? cosmetic.id
        : nameplateId,
    profileFrameId: cosmetic.type == ProfileCosmeticType.profileFrame
        ? cosmetic.id
        : profileFrameId,
    profileEffectId: cosmetic.type == ProfileCosmeticType.profileEffect
        ? cosmetic.id
        : profileEffectId,
    profileBackgroundId: cosmetic.type == ProfileCosmeticType.profileBackground
        ? cosmetic.id
        : profileBackgroundId,
  );

  Map<String, Object?> toJson() => {
    'avatarDecoration': avatarDecorationId,
    'nameplate': nameplateId,
    'profileFrame': profileFrameId,
    'profileEffect': profileEffectId,
    if (profileBackgroundId != 'background.none')
      'profileBackground': profileBackgroundId,
  };

  factory ProfileLoadout.fromJson(Map<String, Object?> json) {
    final savedAvatar =
        json['avatarDecoration'] as String? ??
        json['avatar'] as String? ??
        'avatar.none';
    return ProfileLoadout(
      avatarDecorationId: switch (savedAvatar) {
        'avatar.orbit' => 'avatar.solar-king',
        'avatar.crown' => 'avatar.mad',
        _ => savedAvatar,
      },
      nameplateId: json['nameplate'] as String? ?? 'nameplate.none',
      profileFrameId: json['profileFrame'] as String? ?? 'frame.none',
      profileEffectId: json['profileEffect'] as String? ?? 'effect.none',
      profileBackgroundId:
          json['profileBackground'] as String? ?? 'background.none',
    );
  }
}

class ProfileUserState {
  const ProfileUserState({
    required this.coins,
    required this.ownedIds,
    required this.loadout,
    this.avatarPath,
    this.coverPath,
    this.presence,
    this.name,
    this.nickname,
    this.bio,
    this.frame,
  });

  /// COIN balance: the only currency, spent on cosmetics.
  final int coins;
  final Set<String> ownedIds;
  final ProfileLoadout loadout;
  final String? avatarPath;
  final String? coverPath;
  final ProfilePresence? presence;
  final String? name;
  final String? nickname;
  final String? bio;

  /// Their own layout; null keeps the frame their profile came with.
  final ProfileFrame? frame;

  bool owns(String cosmeticId) => ownedIds.contains(cosmeticId);

  /// Prices only changed slots against the current catalog and ownership.
  /// Null means the selection is unavailable or has an invalid price.
  int? costToEquip(ProfileLoadout next, Iterable<ProfileCosmetic> catalog) {
    var cost = 0;
    for (final type in ProfileCosmeticType.values) {
      final id = next.idFor(type);
      if (id == loadout.idFor(type)) continue;
      final item = catalog
          .where((item) => item.id == id && item.type == type)
          .firstOrNull;
      if (item == null || item.price < 0) return null;
      if (!owns(id)) cost += item.price;
    }
    return cost;
  }

  ProfileUserState copyWith({
    int? coins,
    Set<String>? ownedIds,
    ProfileLoadout? loadout,
    String? avatarPath,
    String? coverPath,
    ProfilePresence? presence,
    String? name,
    String? nickname,
    String? bio,
    ProfileFrame? frame,
  }) => ProfileUserState(
    coins: coins ?? this.coins,
    ownedIds: ownedIds ?? this.ownedIds,
    loadout: loadout ?? this.loadout,
    avatarPath: avatarPath ?? this.avatarPath,
    coverPath: coverPath ?? this.coverPath,
    presence: presence ?? this.presence,
    name: name ?? this.name,
    nickname: nickname ?? this.nickname,
    bio: bio ?? this.bio,
    frame: frame ?? this.frame,
  );
}
