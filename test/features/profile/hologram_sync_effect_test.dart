import 'dart:io';
import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/effect_animations/effect_animations.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_frame_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _effect = 'effect.hologram-sync';
const _effectKey = ValueKey('effect-animation-hologram-sync');
const _base = ProfileLoadout(
  profileFrameId: 'frame.hologram',
  avatarDecorationId: 'avatar.holo-hud',
);

class _HoloProfiles implements ProfileRepository {
  const _HoloProfiles({this.duplicateHeader = false});
  final bool duplicateHeader;

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    initialLoadout: _base,
    frame: duplicateHeader
        ? const ProfileFrame([
            ProfileFrameSection(ProfileFrameSection.header),
            ProfileFrameSection(ProfileFrameSection.header),
            ProfileFrameSection(ProfileFrameSection.message),
          ])
        : ProfileFrame.standard,
  );

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}

Widget _layer({
  bool reduced = false,
  bool ticker = true,
  VoidCallback? action,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: TickerMode(
        enabled: ticker,
        child: Scaffold(
          body: ProfileEffectLayer(
            effectId: _effect,
            child: Center(
              child: TextButton(
                onPressed: action,
                child: const Text('Profile action'),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<List<int>> _pixels(CustomPainter painter, Size size) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  picture.dispose();
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
      .buffer
      .asUint8List()
      .toList();
  image.dispose();
  return bytes;
}

Future<void> _equip(WidgetTester tester) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: false);
  final context = tester.element(find.byType(ProfileFrameView));
  ProviderScope.containerOf(context)
      .read(profileControllerProvider)
      .purchaseAndEquip(
        userId: 'sarnai',
        cosmetic: ProfileCosmeticCatalog.find(_effect)!,
        initialLoadout: _base,
      );
  await tester.pump();
  await tester.pump();
}

void main() {
  test(
    'Hologram Sync saves its own cosmetic slot and opts into avatar protection',
    () {
      final item = ProfileCosmeticCatalog.find(_effect)!;
      final restored = ProfileLoadout.fromJson(_base.equip(item).toJson());
      expect(restored.profileFrameId, 'frame.hologram');
      expect(restored.avatarDecorationId, 'avatar.holo-hud');
      expect(restored.profileEffectId, _effect);
      expect(effectAnimations[_effect]!.protectAvatar, isTrue);
      expect(item.price, 0);
    },
  );

  testWidgets(
    'projection, scan, fragments and lock render deterministically with a quiet seam',
    (tester) async {
      await tester.pumpWidget(_layer(reduced: true));
      final clock = AnimationController(
        vsync: tester,
        duration: effectAnimations[_effect]!.duration,
      );
      addTearDown(clock.dispose);
      final run = (await effectAnimations[_effect]!.start(
        tester.element(find.byType(Scaffold)),
        clock,
      ))!;
      Future<List<int>> frame(double seconds, Size size) async {
        clock.value = seconds / 8;
        return (await tester.runAsync(() => _pixels(run.painter, size)))!;
      }

      const size = Size(480, 720);
      final scan = await frame(2, size);
      expect(scan.any((byte) => byte > 0), isTrue);
      expect(await frame(2, size), equals(scan));
      expect(await frame(3, size), isNot(equals(scan)));
      final robot = await frame(5, size);
      var bodyPixels = 0;
      var lowerBodyPixels = 0;
      for (var i = 3; i < robot.length; i += 4) {
        if (robot[i] <= 32) continue;
        bodyPixels++;
        if (i ~/ 4 ~/ 480 > 400) lowerBodyPixels++;
      }
      expect(
        bodyPixels,
        greaterThan(10000),
        reason: 'The assembled robot is a full profile projection',
      );
      expect(
        lowerBodyPixels,
        greaterThan(1500),
        reason: 'The projection includes a large lower body, not only a head',
      );
      for (final seconds in [0.0, .2, 7.1, 7.8, 8.0]) {
        expect((await frame(seconds, size)).every((byte) => byte == 0), isTrue);
      }
      for (final size in [
        const Size(320, 540),
        const Size(768, 900),
        const Size(844, 300),
      ]) {
        expect((await frame(2, size)).any((byte) => byte > 0), isTrue);
      }
      final recorder = ui.PictureRecorder();
      run.painter.paint(Canvas(recorder), Size.zero);
      recorder.endRecording().dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'effect respects motion gates and fades without intercepting the touch',
    (tester) async {
      await tester.pumpWidget(_layer(reduced: true));
      await tester.pumpAndSettle();
      expect(find.byKey(_effectKey), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_layer());
      await tester.pump();
      expect(find.byKey(_effectKey), findsOneWidget);
      await tester.pumpWidget(_layer(ticker: false));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_layer());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(_layer(reduced: true));
      await tester.pump();
      expect(find.byKey(_effectKey), findsNothing);
      await tester.pumpWidget(const SizedBox());
      var touched = false;
      await tester.pumpWidget(_layer(action: () => touched = true));
      await tester.pump();
      await tester.tap(find.text('Profile action'));
      await tester.pump();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(touched, isTrue);
      expect(find.byKey(_effectKey), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'saved layouts can repeat the header without duplicating the global avatar anchor',
    (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          profileRepositoryProvider.overrideWithValue(
            const _HoloProfiles(duplicateHeader: true),
          ),
        ],
      );
      await _equip(tester);
      expect(find.byKey(_effectKey), findsOneWidget);
      expect(
        tester
            .widget<ProfileEffectLayer>(find.byType(ProfileEffectLayer))
            .avatarKey,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'real Hologram trio keeps the avatar clear across phone, tablet and landscape',
    (tester) async {
      addTearDown(tester.view.reset);
      const capture = bool.fromEnvironment('HOLOGRAM_SYNC_CAPTURE');
      for (final size in [
        const Size(360, 740),
        const Size(390, 844),
        const Size(430, 932),
        const Size(768, 1024),
        const Size(1280, 800),
        const Size(844, 390),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        tester.view
          ..physicalSize = size.height < 600 ? Size(size.width, 740) : size
          ..devicePixelRatio = 1;
        await pumpDollsApp(
          tester,
          initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
          extraOverrides: [
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
            profileRepositoryProvider.overrideWithValue(const _HoloProfiles()),
          ],
        );
        tester.view.physicalSize = size;
        await tester.pump();
        final card = find.byKey(const ValueKey('profile-card'));
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/cover_spring_letter.png'),
            tester.element(card),
          ),
        );
        await _equip(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.byKey(const ValueKey('avatar-decoration-holo-hud')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('hologram-projection-layer')),
          findsOneWidget,
        );
        expect(find.byKey(_effectKey), findsOneWidget);
        final stage = tester.getRect(find.byKey(_effectKey));
        final anchor = tester
            .widget<ProfileEffectLayer>(find.byType(ProfileEffectLayer))
            .avatarKey!;
        expect(anchor.currentContext, isNotNull);
        if (size.width == 390) {
          final center =
              tester
                  .getRect(
                    find.byKey(const ValueKey('profile-avatar-decoration')),
                  )
                  .center -
              stage.topLeft;
          final painter = tester
              .widget<CustomPaint>(find.byKey(_effectKey))
              .painter!;
          final masked = (await tester.runAsync(
            () => _pixels(painter, stage.size),
          ))!;
          final pixel =
              (center.dy.floor() * stage.width.ceil() + center.dx.floor()) * 4 +
              3;
          expect(
            masked[pixel],
            0,
            reason: 'Effect cannot cover the photo or HUD',
          );
          final clock = AnimationController(vsync: tester, value: .25);
          final raw = (await effectAnimations[_effect]!.start(
            tester.element(card),
            clock,
          ))!;
          final unmasked = (await tester.runAsync(
            () => _pixels(raw.painter, stage.size),
          ))!;
          clock.dispose();
          expect(
            unmasked[pixel],
            greaterThan(0),
            reason: 'The bound avatar mask removes the projected light',
          );
        }
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.ancestor(of: card, matching: find.byType(RepaintBoundary)).last,
        );
        Future<void> screenshot(String name) async {
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('build/hologram-sync-preview/$name.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        if (capture) await screenshot('page-${size.width.toInt()}');
        if (capture && size.width == 390) {
          await tester.pump(const Duration(seconds: 6));
          for (var frame = 0; frame < 120; frame++) {
            if (frame > 0) {
              await tester.pump(const Duration(microseconds: 66667));
            }
            await screenshot('frames/${frame.toString().padLeft(3, '0')}');
            if (frame == 18 || frame == 42 || frame == 75) {
              await screenshot('page-390-$frame');
            }
          }
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'profile studio can equip Hologram Sync while leaving the paired frame and HUD selected',
    (tester) async {
      tester.view
        ..physicalSize = const Size(800, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpDollsApp(
        tester,
        initialLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          profileRepositoryProvider.overrideWithValue(const _HoloProfiles()),
        ],
      );
      await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('cosmetic-category-profileEffect')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('cosmetic-effect.hologram-sync')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ProfileFrameView));
      final loadout = ProviderScope.containerOf(context)
          .read(profileControllerProvider)
          .stateFor('you')
          .loadout;
      expect(loadout.profileEffectId, _effect);
      expect(loadout.profileFrameId, 'frame.hologram');
      expect(loadout.avatarDecorationId, 'avatar.holo-hud');
      expect(tester.takeException(), isNull);
    },
  );
}
