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
import 'package:dollsmanga_mobile_app/features/profile/presentation/avatar_decorations/avatar_decorations.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame_decorations/frame_decorations.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame_decorations/solar_system_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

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

Widget _motionFrame({
  bool reduceMotion = false,
  bool tickerEnabled = true,
  VoidCallback? onAction,
}) {
  final spec = frameDecorations['frame.solar-system']!;
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: TickerMode(
          enabled: tickerEnabled,
          child: Scaffold(
            body: Builder(
              builder: (context) => Stack(
                fit: StackFit.expand,
                children: [
                  CustomScrollView(
                    slivers: [
                      spec.topSliver(context),
                      SliverToBoxAdapter(
                        child: TextButton(
                          onPressed: onAction,
                          child: const Text('Profile action'),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                      spec.bottomSliver(context),
                    ],
                  ),
                  spec.postsOverlay()!,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('solar frame equips independently and survives saved loadout JSON', () {
    final cosmetic = ProfileCosmeticCatalog.find('frame.solar-system')!;
    final equipped = const ProfileLoadout(
      avatarDecorationId: 'avatar.solar-king',
      profileEffectId: 'effect.samurai-fight',
    ).equip(cosmetic);
    final restored = ProfileLoadout.fromJson(equipped.toJson());
    expect(restored.profileFrameId, cosmetic.id);
    expect(restored.avatarDecorationId, 'avatar.solar-king');
    expect(restored.profileEffectId, 'effect.samurai-fight');
    expect(
      frameDecorations[restored.profileFrameId],
      isA<SolarSystemFrameDecoration>(),
    );
  });

  testWidgets('solar artwork keeps content usable at phone and tablet sizes', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    const capture = bool.fromEnvironment('SOLAR_FRAME_CAPTURE');
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
    ]) {
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      await pumpDollsApp(
        tester,
        initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          profileRepositoryProvider.overrideWithValue(const _SolarProfiles()),
        ],
      );
      final top = tester.getRect(
        find.byKey(const ValueKey('frame-decoration-top')),
      );
      final card = tester.getRect(find.byKey(const ValueKey('profile-card')));
      final avatar = tester.getRect(
        find.byKey(const ValueKey('profile-avatar-decoration')),
      );
      final left = tester.getRect(
        find.byKey(const ValueKey('frame-decoration-post-left')),
      );
      final right = tester.getRect(
        find.byKey(const ValueKey('frame-decoration-post-right')),
      );
      final button = tester.getRect(find.byType(FilledButton));
      expect(top.width, lessThanOrEqualTo(FrameDecorationSpec.maxWidth));
      expect(top.bottom, lessThanOrEqualTo(card.top));
      expect(left.width, SolarSystemFrameDecoration.rimWidth);
      expect(left.right, lessThanOrEqualTo(avatar.left));
      expect(left.right, lessThanOrEqualTo(button.left));
      expect(right.left, greaterThanOrEqualTo(button.right));
      expect(find.byType(ProfileAvatarDecoration), findsOneWidget);
      expect(tester.takeException(), isNull);

      if (capture) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('profile-card')),
                matching: find.byType(RepaintBoundary),
              )
              .last,
        );
        await tester.runAsync(() async {
          final shot = await boundary.toImage(pixelRatio: 2);
          final bytes = await shot.toByteData(format: ui.ImageByteFormat.png);
          final folder = Directory('build/solar-frame-preview')
            ..createSync(recursive: true);
          File('${folder.path}/page-${size.width.toInt()}.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          shot.dispose();
        });
      }
    }
  });

  testWidgets(
    'reduced motion keeps the frame still and profile actions usable',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _motionFrame(reduceMotion: true, onAction: () => tapped = true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile action'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue, reason: 'Rims must not intercept profile actions');
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump(const Duration(seconds: 20));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('orbits move around the largest sun and loop continuously', (
    tester,
  ) async {
    await tester.pumpWidget(_motionFrame());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    final paint = tester
        .widget<CustomPaint>(find.byKey(const ValueKey('solar-orbit-layer')))
        .painter!;
    Future<List<int>> snapshot(String name) async =>
        (await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          paint.paint(Canvas(recorder), const Size(480, 192));
          final picture = recorder.endRecording();
          final image = await picture.toImage(480, 192);
          picture.dispose();
          final rgba = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final bytes = rgba.buffer.asUint8List().toList();
          if (const bool.fromEnvironment('SOLAR_FRAME_CAPTURE')) {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            final folder = Directory('build/solar-frame-preview')
              ..createSync(recursive: true);
            File('${folder.path}/orbit-$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
          image.dispose();
          return bytes;
        }))!;
    final initial = await snapshot('0');
    // The sun's solid disc spans 88px, larger even than Saturn's ring span.
    int alpha(int x, int y) => initial[(y * 480 + x) * 4 + 3];
    expect(alpha(200, 96), 255);
    expect(alpha(280, 96), 255);
    await tester.pump(const Duration(seconds: 6));
    expect(await snapshot('6'), isNot(equals(initial)));
    await tester.pump(const Duration(seconds: 6));
    await snapshot('12');
    await tester.pump(const Duration(seconds: 12));
    await snapshot('24');
    await tester.pump(const Duration(seconds: 24));
    expect(
      await snapshot('48'),
      equals(initial),
      reason: 'No jump at the loop boundary',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'orbit clock pauses offscreen, in background, and when motion is disabled',
    (tester) async {
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(_motionFrame(reduceMotion: true));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(_motionFrame(tickerEnabled: false));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(600);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      position.jumpTo(0);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
