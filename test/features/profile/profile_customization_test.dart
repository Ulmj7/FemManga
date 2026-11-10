import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  const selection = ProfileLoadout(
    avatarDecorationId: 'avatar.solar-king',
    profileFrameId: 'frame.hologram',
    profileEffectId: 'effect.samurai-fight',
  );

  test(
    'applies a combination once, ignores a forged balance, and persists',
    () async {
      final disk = InMemoryStorage();
      final local = LocalState(disk);
      await local.restore();
      final controller = ProfileController(local);
      addTearDown(controller.dispose);
      addTearDown(local.dispose);
      final draft = controller
          .stateFor('alice', initialCoins: 700)
          .copyWith(
            loadout: selection,
            name: '  Alice  ',
            nickname: ' reader ',
            bio: ' hello ',
            avatarPath: 'assets/images/cover_moonlit_heir.png',
            coverPath: 'assets/images/cover_exiled_queen.png',
            coins: 999999,
            ownedIds: selection.equippedIds,
          );
      expect(controller.stateFor('alice', initialCoins: 700).coins, 700);
      var notifications = 0;
      controller.addListener(() => notifications++);
      expect(
        controller.applyCustomization(
          userId: 'alice',
          initialCoins: 700,
          draft: draft,
          catalog: ProfileCosmeticCatalog.items,
        ),
        CosmeticActionResult.purchased,
      );
      final saved = controller.stateFor('alice');
      // Solar King 120 + Samurai's Fight 500 come off the real 700, not the
      // forged 999999 in the draft.
      expect(saved.coins, 80);
      expect(saved.loadout.toJson(), selection.toJson());
      expect(saved.name, 'Alice');
      expect(saved.nickname, 'reader');
      expect(saved.bio, 'hello');
      expect(saved.ownedIds, containsAll(selection.equippedIds));
      expect(notifications, 1);
      expect(controller.stateFor('bob').coins, 0);
      expect(controller.stateFor('bob').loadout.profileEffectId, 'effect.none');
      expect(
        controller.applyCustomization(
          userId: 'alice',
          draft: draft,
          catalog: ProfileCosmeticCatalog.items,
        ),
        CosmeticActionResult.equipped,
      );
      expect(controller.stateFor('alice').coins, 80);
      await local.flush();
      final restartedLocal = LocalState(disk);
      await restartedLocal.restore();
      final restarted = ProfileController(restartedLocal);
      addTearDown(restarted.dispose);
      addTearDown(restartedLocal.dispose);
      expect(restarted.stateFor('alice').loadout.toJson(), selection.toJson());
      expect(restarted.stateFor('alice').coins, 80);
      expect(restarted.stateFor('alice').avatarPath, draft.avatarPath);
      expect(restarted.stateFor('alice').coverPath, draft.coverPath);
    },
  );

  test('insufficient COIN rejects the whole draft, including free slots and details', () async {
    final local = LocalState(InMemoryStorage());
    await local.restore();
    final controller = ProfileController(local);
    addTearDown(controller.dispose);
    addTearDown(local.dispose);
    final original = controller.stateFor('you', initialCoins: 619);
    var notifications = 0;
    controller.addListener(() => notifications++);
    expect(
      controller.applyCustomization(
        userId: 'you',
        initialCoins: 619,
        draft: original.copyWith(loadout: selection, name: 'Changed'),
        catalog: ProfileCosmeticCatalog.items,
      ),
      CosmeticActionResult.insufficientCoins,
    );
    final saved = controller.stateFor('you', initialCoins: 619);
    expect(saved.loadout.toJson(), original.loadout.toJson());
    expect(saved.ownedIds, original.ownedIds);
    expect(saved.coins, 619);
    expect(saved.name, isNull);
    expect(notifications, 0);
  });

  test(
    'unknown, wrong-slot and negative-price items cannot be applied',
    () async {
      final local = LocalState(InMemoryStorage());
      await local.restore();
      final controller = ProfileController(local);
      addTearDown(controller.dispose);
      addTearDown(local.dispose);
      final original = controller.stateFor('you', initialCoins: 1000);
      for (final item in [
        const ProfileCosmetic(
          id: 'effect.invalid',
          type: ProfileCosmeticType.profileEffect,
          name: 'Invalid',
          description: '',
          price: -50,
        ),
        const ProfileCosmetic(
          id: 'effect.invalid',
          type: ProfileCosmeticType.profileFrame,
          name: 'Wrong slot',
          description: '',
          price: 0,
        ),
      ]) {
        expect(
          controller.applyCustomization(
            userId: 'you',
            initialCoins: 1000,
            draft: original.copyWith(
              loadout: const ProfileLoadout(profileEffectId: 'effect.invalid'),
            ),
            catalog: [item],
          ),
          CosmeticActionResult.invalidSelection,
        );
      }
      expect(
        controller.applyCustomization(
          userId: 'you',
          initialCoins: 1000,
          draft: original.copyWith(loadout: selection),
          catalog: const [],
        ),
        CosmeticActionResult.invalidSelection,
      );
      expect(controller.stateFor('you', initialCoins: 1000).coins, 1000);
      expect(controller.stateFor('you').loadout.profileEffectId, 'effect.none');
    },
  );
}
