import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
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

const _effect = 'effect.shooting-stars';
const _effectKey = ValueKey('effect-animation-shooting-stars');

class _EmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_EmptyPainter oldDelegate) => false;
}

Widget _layer({
  String effect = _effect,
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
            effectId: effect,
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

class _SolarProfiles implements ProfileRepository {
  const _SolarProfiles();

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    initialLoadout: const ProfileLoadout(profileFrameId: 'frame.solar-system'),
  );

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}

void main() {
  test(
    'effect registry matches the shop and shooting stars persist independently',
    () {
      final shop = ProfileCosmeticCatalog.ofType(
        ProfileCosmeticType.profileEffect,
      );
      expect(
        shop
            .where((item) => item.id != 'effect.none')
            .map((item) => item.id)
            .toSet(),
        effectAnimations.keys.toSet(),
      );
      final loadout = const ProfileLoadout(
        profileFrameId: 'frame.solar-system',
        avatarDecorationId: 'avatar.solar-king',
      ).equip(ProfileCosmeticCatalog.find(_effect)!);
      final restored = ProfileLoadout.fromJson(loadout.toJson());
      expect(ProfileCosmeticCatalog.find(_effect)!.name, 'Meteor Shower');
      expect(effectAnimations[_effect]!.protectAvatar, isTrue);
      expect(restored.profileEffectId, _effect);
      expect(restored.profileFrameId, 'frame.solar-system');
      expect(restored.avatarDecorationId, 'avatar.solar-king');
    },
  );

  testWidgets(
    'shooting stars descend diagonally, render deterministically, and leave a quiet seam',
    (tester) async {
      await tester.pumpWidget(_layer(reduced: true));
      final spec = effectAnimations[_effect]!;
      final clock = AnimationController(vsync: tester, duration: spec.duration);
      addTearDown(clock.dispose);
      final run = await tester.runAsync(
        () => spec.start(tester.element(find.byType(Scaffold)), clock),
      );
      expect(run, isNotNull);
      Future<List<int>> frame(double seconds, Size size) async {
        clock.value = seconds / spec.duration.inSeconds;
        return (await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          run!.painter.paint(Canvas(recorder), size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          picture.dispose();
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List().toList();
          if (const bool.fromEnvironment('SHOOTING_STARS_CAPTURE') &&
              size.width == 480) {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            final folder = Directory('build/shooting-stars-preview')
              ..createSync(recursive: true);
            File('${folder.path}/effect-$seconds.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
          image.dispose();
          return bytes;
        }))!;
      }

      Offset coreCenter(List<int> bytes) {
        var x = 0.0, y = 0.0, count = 0;
        for (var i = 3; i < bytes.length; i += 4) {
          if (bytes[i] < 210) continue;
          final pixel = i ~/ 4;
          x += pixel % 480;
          y += pixel ~/ 480;
          count++;
        }
        expect(count, greaterThan(0));
        return Offset(x / count, y / count);
      }

      const size = Size(480, 720);
      final early = coreCenter(await frame(1.1, size));
      final laterBytes = await frame(1.6, size);
      var substantialPixels = 0;
      var fieryPixels = 0;
      for (var i = 0; i < laterBytes.length; i += 4) {
        if (laterBytes[i + 3] > 80) substantialPixels++;
        if (laterBytes[i + 3] > 80 && laterBytes[i] > laterBytes[i + 2] * 1.3) {
          fieryPixels++;
        }
      }
      expect(
        substantialPixels,
        greaterThan(8000),
        reason: 'Meteors occupy a substantial area rather than tiny sparks',
      );
      expect(
        fieryPixels,
        greaterThan(3000),
        reason: 'Molten rocks and fire plumes carry a warm meteor palette',
      );
      final later = coreCenter(laterBytes);
      expect(later.dx, lessThan(early.dx));
      expect(later.dy, greaterThan(early.dy));
      expect(await frame(1.6, size), equals(laterBytes));
      for (final seconds in [0.0, .19, 8.7, 9.99, 10.0]) {
        expect(
          (await frame(seconds, size)).every((byte) => byte == 0),
          isTrue,
          reason: 'Quiet, clear loop boundary at ${seconds}s',
        );
      }
      for (final size in const [
        Size(360, 630),
        Size(768, 870),
        Size(844, 300),
      ]) {
        final bytes = await frame(4.9, size);
        expect(bytes.any((byte) => byte > 0), isTrue);
      }
      final empty = ui.PictureRecorder();
      run!.painter.paint(Canvas(empty), Size.zero);
      empty.endRecording().dispose();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'touch dismisses the effect and still reaches the profile action',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(_layer(action: () => taps++));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.byKey(_effectKey), findsOneWidget);
      await tester.tap(find.text('Profile action'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(taps, 1);
      expect(find.byKey(_effectKey), findsNothing);
      // Allow the button's own ink feedback to finish after the effect fades.
      await tester.pumpAndSettle(
        const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('reduced motion suppresses stars on entry and during playback', (
    tester,
  ) async {
    await tester.pumpWidget(_layer(reduced: true));
    await tester.pump();
    expect(find.byKey(_effectKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_layer());
    await tester.pump();
    expect(find.byKey(_effectKey), findsOneWidget);
    await tester.pumpWidget(_layer(reduced: true));
    await tester.pump();
    expect(find.byKey(_effectKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('background and TickerMode pause without losing the phase', (
    tester,
  ) async {
    await tester.pumpWidget(_layer());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(seconds: 20));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(_effectKey), findsOneWidget);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(_layer(ticker: false));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(_layer());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(_layer(effect: 'effect.none'));
    await tester.pump();
    expect(find.byKey(_effectKey), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'changing effects during an asynchronous load starts the newly selected effect',
    (tester) async {
      final pending = Completer<EffectRun?>();
      const loading = 'effect.test-loading';
      effectAnimations[loading] = EffectAnimationSpec(
        duration: const Duration(seconds: 10),
        start: (_, _) => pending.future,
      );
      addTearDown(() => effectAnimations.remove(loading));
      await tester.pumpWidget(_layer(effect: loading));
      await tester.pumpWidget(_layer());
      pending.complete(null);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_effectKey), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'enabling reduced motion during loading prevents a late effect from starting',
    (tester) async {
      final pending = Completer<EffectRun?>();
      const loading = 'effect.test-loading';
      var disposed = 0;
      effectAnimations[loading] = EffectAnimationSpec(
        duration: const Duration(seconds: 10),
        start: (_, _) => pending.future,
      );
      addTearDown(() => effectAnimations.remove(loading));
      await tester.pumpWidget(_layer(effect: loading));
      await tester.pumpWidget(_layer(effect: loading, reduced: true));
      pending.complete(EffectRun(_EmptyPainter(), dispose: () => disposed++));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('effect-animation-test-loading')),
        findsNothing,
      );
      expect(disposed, 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'live profile shows the selectable shower with solar frame at every width',
    (tester) async {
      addTearDown(tester.view.reset);
      const capture = bool.fromEnvironment('SHOOTING_STARS_CAPTURE');
      for (final size in const [
        Size(360, 740),
        Size(390, 844),
        Size(430, 932),
        Size(768, 1024),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        await pumpDollsApp(
          tester,
          initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
          extraOverrides: [
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
            profileRepositoryProvider.overrideWithValue(const _SolarProfiles()),
          ],
        );
        final context = tester.element(find.byType(ProfileFrameView));
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/cover_spring_letter.png'),
            context,
          ),
        );
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: false);
        final controller = ProviderScope.containerOf(context)
            .read(profileControllerProvider);
        controller.purchaseAndEquip(
          userId: 'sarnai',
          cosmetic: ProfileCosmeticCatalog.find(_effect)!,
          initialLoadout: const ProfileLoadout(
            profileFrameId: 'frame.solar-system',
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byKey(_effectKey), findsOneWidget);
        expect(
          find.byKey(const ValueKey('frame-decoration-top')),
          findsOneWidget,
        );
        final stage = tester.getRect(find.byKey(_effectKey));
        expect(stage.width, size.width);
        expect(stage.height, lessThan(size.height));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('profile-card')),
                matching: find.byType(RepaintBoundary),
              )
              .last,
        );
        Future<void> screenshot(String filename) async {
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final folder = Directory('build/shooting-stars-preview')
              ..createSync(recursive: true);
            final file = File('${folder.path}/$filename.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        if (capture && size.width == 390) {
          // A real Flutter render sequence for the motion preview, 15fps / 10s.
          for (var frame = 0; frame < 150; frame++) {
            await tester.pump(const Duration(microseconds: 66667));
            await screenshot('frames/${frame.toString().padLeft(3, '0')}');
            if (frame == 20 || frame == 32 || frame == 73) {
              await screenshot('page-390-$frame');
            }
          }
        } else {
          await tester.pump(const Duration(milliseconds: 1450));
          if (capture) await screenshot('page-${size.width.toInt()}');
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
