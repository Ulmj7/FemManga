import '../domain/profile_cosmetic.dart';

abstract final class ProfileCosmeticCatalog {
  static const items = <ProfileCosmetic>[
    ProfileCosmetic(
      id: 'avatar.none',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Энгийн',
      description: 'Нэмэлт чимэглэлгүй avatar.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'avatar.mad',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Mad',
      description: 'Улаан уурын тэмдэг, анхааруулах bubble-тэй чимэглэл.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'avatar.solar-king',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Solar King',
      description: 'Avatar-ыг дөрвөн секунд тутам тойрох жижиг гарагууд.',
      price: 120,
    ),
    ProfileCosmetic(
      id: 'avatar.portal-bros',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Portal Bros',
      description: 'Дөрвөн секунд тутам ногоон портал avatar-ыг бүрхэнэ.',
      price: 150,
    ),
    ProfileCosmetic(
      id: 'avatar.shogun-lord',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Lone Samurai',
      description: 'Алтан эвэртэй улаан кабуто өмссөн ганц самурай дөрвөн секунд тутам катанагаар цавчина.',
      price: 200,
    ),
    ProfileCosmetic(
      id: 'avatar.haunted',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Haunted',
      description: 'Дөрвөн секунд тутам сүнс avatar-ыг тойрч, айлгах царайгаар урагш дайрна.',
      price: 180,
    ),
    ProfileCosmetic(
      id: 'avatar.love-beam',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Love Beam',
      description:
          'Дөрвөн секунд тутам хоёр гар зүрх үүсгэж, хайрын туяа цацруулна.',
      price: 150,
    ),
    ProfileCosmetic(
      id: 'avatar.money-neko',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Money Neko',
      description: 'Дөрвөн секунд тутам азын муур сарвуугаараа дуудаж, алтан туяа цацруулна.',
      price: 200,
    ),
    ProfileCosmetic(
      id: 'avatar.sleepy-puppy',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Sleepy Puppy',
      description: 'Нойрмог гөлөгний малгай: хурхирч, Z z z хөвүүлнэ.',
      price: 150,
    ),
    ProfileCosmetic(
      id: 'avatar.holo-hud',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Holo HUD',
      description: 'Ирээдүйн голограмм HUD: дөрвөн секунд тутам avatar-ыг скан хийж түгжинэ.',
      price: 220,
    ),
    ProfileCosmetic(
      id: 'avatar.boxer',
      type: ProfileCosmeticType.avatarDecoration,
      name: 'Boxer',
      description:
          'Боксын малгай, бээлий: дөрвөн секунд тутам баруун гараар цохино.',
      price: 180,
    ),
    ProfileCosmetic(
      id: 'frame.none',
      type: ProfileCosmeticType.profileFrame,
      name: 'Энгийн',
      description: 'Нэмэлт хүрээгүй профайл.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'frame.shinto-shrine',
      type: ProfileCosmeticType.profileFrame,
      name: 'Shinto Shrine',
      description: 'Тории хаалга, нарс мод, чулуун зам, улаан баганууд профайлыг хүрээлнэ.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'frame.solar-system',
      type: ProfileCosmeticType.profileFrame,
      name: 'Solar System',
      description: 'Нар, найман гараг, Санчирын цагираг, ододтой мананцар профайлыг хүрээлнэ.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'frame.hologram',
      type: ProfileCosmeticType.profileFrame,
      name: 'Hologram',
      description: 'Гэрэлт болор, скан туяа, цэнхэр хэлхээт хүрээ. Holo HUD avatar чимэглэлтэй хослоно.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'effect.none',
      type: ProfileCosmeticType.profileEffect,
      name: 'Энгийн',
      description: 'Нэмэлт эффектгүй профайл.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'effect.hologram-sync',
      type: ProfileCosmeticType.profileEffect,
      name: 'Hologram Sync',
      description: 'Аварга голограмм робот угсарч гарч ирээд, гараасаа энергийн цагираг цацруулна. Hologram хүрээ, Holo HUD-тай хослоно.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'effect.shooting-stars',
      type: ProfileCosmeticType.profileEffect,
      name: 'Meteor Shower',
      description: 'Том солирууд галан сүүлтэйгээр профайл руу бууж, халуун хэлтэрхий болон оч цацруулна. 10 секунд тутам давтагдана.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'effect.samurai-fight',
      type: ProfileCosmeticType.profileEffect,
      name: "Samurai's Fight",
      description: 'Самурай, тории хаалга, улаан нар, сэлэмний цавчилт профайл дээр 90% бүдэг харагдана. 10 секунд тутам давтагдана.',
      price: 500,
    ),
    ProfileCosmetic(
      id: 'background.none',
      type: ProfileCosmeticType.profileBackground,
      name: 'Энгийн',
      description: 'Өөрийн дэвсгэр зураг.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'background.moonlit-heir',
      type: ProfileCosmeticType.profileBackground,
      name: 'Moonlit Heir',
      description: 'Moonlit Heir profile background.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'background.cloud-guardian',
      type: ProfileCosmeticType.profileBackground,
      name: 'Cloud Guardian',
      description: 'Cloud Guardian profile background.',
      price: 0,
    ),
    ProfileCosmetic(
      id: 'background.time-whisper',
      type: ProfileCosmeticType.profileBackground,
      name: 'Time Whisper',
      description: 'Time Whisper profile background.',
      price: 0,
    ),
  ];

  static String? backgroundPath(String id) => switch (id) {
    'background.moonlit-heir' =>
      'assets/images/manga_detail/moonlit_heir/background.png',
    'background.cloud-guardian' =>
      'assets/images/manga_detail/cloud_guardian/background.png',
    'background.time-whisper' =>
      'assets/images/manga_detail/time_whisper/background.png',
    _ => null,
  };

  static List<ProfileCosmetic> ofType(ProfileCosmeticType type) =>
      items.where((item) => item.type == type).toList(growable: false);

  static ProfileCosmetic? find(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }
}
