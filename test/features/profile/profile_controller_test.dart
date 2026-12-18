import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_effects.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStorage implements LocalStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

void main() {
  test('purchase deducts once, equips, and survives restart', () async {
    final disk = _MemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local);
    final solarKing = ProfileCosmeticCatalog.find('avatar.solar-king')!;

    expect(
      controller.purchaseAndEquip(
        userId: 'you',
        cosmetic: solarKing,
        initialCoins: 130,
      ),
      CosmeticActionResult.purchased,
    );
    expect(controller.stateFor('you').coins, 10);
    expect(controller.stateFor('you').loadout.avatarDecorationId, solarKing.id);
    expect(
      controller.purchaseAndEquip(userId: 'you', cosmetic: solarKing),
      CosmeticActionResult.equipped,
    );
    expect(controller.stateFor('you').coins, 10);
    await local.flush();

    final restoredLocal = LocalState(disk);
    await restoredLocal.restore();
    final restored = ProfileController(restoredLocal);
    expect(restored.stateFor('you').coins, 10);
    expect(restored.stateFor('you').loadout.avatarDecorationId, solarKing.id);

    controller.dispose();
    restored.dispose();
    local.dispose();
    restoredLocal.dispose();
  });

  test('a balance saved before COIN replaced XP carries over', () async {
    final disk = _MemoryStorage();
    var local = LocalState(disk);
    await local.restore();
    // The old save format: the balance under `points`, plus chapter rewards.
    local.setFeature('profile.customization.v1', {
      'users': {
        'you': {
          'points': 321,
          'rewardedChapters': ['manga::chapter-1'],
        },
      },
    });
    await local.flush();
    local.dispose();

    local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local);
    expect(controller.stateFor('you').coins, 321);

    controller.dispose();
    local.dispose();
  });

  test('insufficient coins cannot unlock a cosmetic', () async {
    final local = LocalState(_MemoryStorage());
    await local.restore();
    final controller = ProfileController(local);
    final solarKing = ProfileCosmeticCatalog.find('avatar.solar-king')!;

    expect(
      controller.purchaseAndEquip(
        userId: 'you',
        cosmetic: solarKing,
        initialCoins: solarKing.price - 1,
      ),
      CosmeticActionResult.insufficientCoins,
    );
    final state = controller.stateFor('you', initialCoins: solarKing.price - 1);
    expect(state.coins, solarKing.price - 1);
    expect(state.owns(solarKing.id), isFalse);

    controller.dispose();
    local.dispose();
  });

  test('catalog starts with Mad and Solar King avatar decorations', () {
    final decorations = ProfileCosmeticCatalog.ofType(
      ProfileCosmeticType.avatarDecoration,
    );
    expect(
      decorations.map((item) => item.id),
      containsAll(['avatar.mad', 'avatar.solar-king']),
    );
    expect(ProfileAvatarDecoration.cycle, const Duration(seconds: 4));
    expect(ProfileCosmeticType.values, [
      ProfileCosmeticType.avatarDecoration,
      ProfileCosmeticType.nameplate,
      ProfileCosmeticType.profileFrame,
      ProfileCosmeticType.profileEffect,
      ProfileCosmeticType.profileBackground,
    ]);
  });

  test('legacy orbit decoration migrates to Solar King', () {
    final loadout = ProfileLoadout.fromJson({'avatar': 'avatar.orbit'});
    expect(loadout.avatarDecorationId, 'avatar.solar-king');
  });

  test('custom avatar and cover paths survive restart', () async {
    final disk = _MemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local)
      ..setAvatarPath(userId: 'you', avatarPath: r'C:\avatars\me.jpg')
      ..setCoverPath(userId: 'you', coverPath: r'C:\covers\me.jpg');
    await local.flush();

    final restoredLocal = LocalState(disk);
    await restoredLocal.restore();
    final restored = ProfileController(restoredLocal);
    expect(restored.stateFor('you').avatarPath, r'C:\avatars\me.jpg');
    expect(restored.stateFor('you').coverPath, r'C:\covers\me.jpg');

    controller.dispose();
    restored.dispose();
    local.dispose();
    restoredLocal.dispose();
  });

  test('presence choice survives restart', () async {
    final disk = _MemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local)
      ..setPresence(userId: 'you', presence: ProfilePresence.unknown);
    await local.flush();

    final restoredLocal = LocalState(disk);
    await restoredLocal.restore();
    final restored = ProfileController(restoredLocal);
    expect(restored.stateFor('you').presence, ProfilePresence.unknown);

    controller.dispose();
    restored.dispose();
    local.dispose();
    restoredLocal.dispose();
  });

  test('profile details are trimmed and survive restart', () async {
    final disk = _MemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local)
      ..setProfileDetails(
        userId: 'you',
        name: '  Шинэ нэр  ',
        nickname: '  Од  ',
        bio: '  Миний танилцуулга  ',
        initialCoins: 25,
      );
    await local.flush();
    final restoredLocal = LocalState(disk);
    await restoredLocal.restore();
    final restored = ProfileController(restoredLocal);
    final state = restored.stateFor('you');
    expect(state.name, 'Шинэ нэр');
    expect(state.nickname, 'Од');
    expect(state.bio, 'Миний танилцуулга');
    expect(state.coins, 25);
    controller.dispose();
    restored.dispose();
    local.dispose();
    restoredLocal.dispose();
  });
  test('a bio is trimmed, preserves text, and survives restart', () async {
    final disk = _MemoryStorage();
    final local = LocalState(disk);
    await local.restore();
    final controller = ProfileController(local);
    expect(controller.stateFor('you').bio, isNull);

    controller.setProfileDetails(
      userId: 'you',
      name: 'Та',
      nickname: '',
      bio: '  Сайн \n  байна  уу  ',
    );
    expect(controller.stateFor('you').bio, 'Сайн \n  байна  уу');

    controller.setProfileDetails(
      userId: 'you',
      name: 'Та',
      nickname: '',
      bio: '😀' * 200,
    );
    expect(controller.stateFor('you').bio!.runes.length, 200);

    controller.setProfileDetails(
      userId: 'you',
      name: 'Та',
      nickname: '',
      bio: 'Хадгалагдана',
    );
    await local.flush();
    final restoredLocal = LocalState(disk);
    await restoredLocal.restore();
    final restored = ProfileController(restoredLocal);
    expect(restored.stateFor('you').bio, 'Хадгалагдана');

    controller.dispose();
    restored.dispose();
    local.dispose();
    restoredLocal.dispose();
  });

  test('a blank bio clears it instead of falling back to the seed', () {
    final controller = ProfileController(LocalState(_MemoryStorage()));
    controller.setProfileDetails(
      userId: 'you',
      name: 'Та',
      nickname: '',
      bio: 'Нэг',
    );
    controller.setProfileDetails(
      userId: 'you',
      name: 'Та',
      nickname: '',
      bio: '   ',
    );
    // Empty, not null: null would let the seeded bio show again.
    expect(controller.stateFor('you').bio, '');
    controller.dispose();
  });
}
