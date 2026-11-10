import 'dart:io';
import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/core/widgets.dart';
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
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame_decorations/hologram_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/hologram/holo_palette.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _frame = 'frame.hologram';
const _motionKey = ValueKey('hologram-projection-layer');
const _loadout = ProfileLoadout(
  profileFrameId: _frame,
  avatarDecorationId: 'avatar.holo-hud',
);

class _HologramProfiles implements ProfileRepository {
  const _HologramProfiles();

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    initialLoadout: _loadout,
  );

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}

Widget _motionFrame({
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
          body: Builder(
            builder: (context) {
              final spec = frameDecorations[_frame]!;
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomScrollView(
                    slivers: [
                      spec.topSliver(context),
                      SliverToBoxAdapter(
                        child: TextButton(
                          onPressed: action,
                          child: const Text('Profile action'),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                      spec.bottomSliver(context),
                    ],
                  ),
                  spec.postsOverlay()!,
                ],
              );
            },
          ),
        ),
      ),
    ),
  ),
);

void main() {
  test(
    'hologram shares HUD colors and survives independent saved selection',
    () {
      final item = ProfileCosmeticCatalog.find(_frame)!;
      final loadout = const ProfileLoadout(
        avatarDecorationId: 'avatar.holo-hud',
        profileEffectId: 'effect.shooting-stars',
      ).equip(item);
      final restored = ProfileLoadout.fromJson(loadout.toJson());
      expect(restored.profileFrameId, _frame);
      expect(restored.avatarDecorationId, 'avatar.holo-hud');
      expect(restored.profileEffectId, 'effect.shooting-stars');
      expect(frameDecorations[_frame], isA<HologramFrameDecoration>());
      expect(avatarDecorations['avatar.holo-hud']!.border, HoloPalette.cyan);
      expect(item.price, 0);
    },
  );

  testWidgets(
    'projection moves and wraps continuously without replacing its painter',
    (tester) async {
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      final painter = tester
          .widget<CustomPaint>(find.byKey(_motionKey))
          .painter!;
      Future<List<int>> pixels() async => (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), const Size(480, 174));
        final picture = recorder.endRecording();
        final image = await picture.toImage(480, 174);
        picture.dispose();
        final result = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List().toList();
        image.dispose();
        return result;
      }))!;
      final initial = await pixels();
      await tester.pump(const Duration(seconds: 2));
      expect(await pixels(), isNot(equals(initial)));
      expect(
        tester.widget<CustomPaint>(find.byKey(_motionKey)).painter,
        same(painter),
      );
      await tester.pump(const Duration(seconds: 6));
      expect(
        await pixels(),
        equals(initial),
        reason: 'No jump at the eight-second seam',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'frame clock stops under motion preferences, backgrounding and offscreen scrolling',
    (tester) async {
      await tester.pumpWidget(_motionFrame(reduced: true));
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(_motionFrame(reduced: true));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(_motionFrame());
      await tester.pump();
      await tester.pumpWidget(_motionFrame(ticker: false));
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

  testWidgets(
    'decorative rails leave profile actions usable with reduced motion',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _motionFrame(reduced: true, action: () => tapped = true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile action'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'Hologram and Holo HUD fit real phone, tablet and landscape profiles',
    (tester) async {
      addTearDown(tester.view.reset);
      const capture = bool.fromEnvironment('HOLOGRAM_CAPTURE');
      for (final size in const [
        Size(360, 740),
        Size(390, 844),
        Size(430, 932),
        Size(768, 1024),
        Size(1280, 800),
        Size(844, 390),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        tester.view
          // Dismiss the app's startup sheet at a height where its close
          // control is visible, then lay out the actual landscape viewport.
          ..physicalSize = size.height < 600 ? Size(size.width, 740) : size
          ..devicePixelRatio = 1;
        await pumpDollsApp(
          tester,
          initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
          extraOverrides: [
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
            profileRepositoryProvider.overrideWithValue(
              const _HologramProfiles(),
            ),
          ],
        );
        tester.view.physicalSize = size;
        await tester.pump();
        final cardFinder = find.byKey(const ValueKey('profile-card'));
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/cover_spring_letter.png'),
            tester.element(cardFinder),
          ),
        );
        await tester.pump();
        final top = tester.getRect(
          find.byKey(const ValueKey('frame-decoration-top')),
        );
        final card = tester.getRect(cardFinder);
        final avatar = tester.getRect(
          find.byKey(const ValueKey('profile-avatar-decoration')),
        );
        final left = tester.getRect(
          find.byKey(const ValueKey('frame-decoration-post-left')),
        );
        final right = tester.getRect(
          find.byKey(const ValueKey('frame-decoration-post-right')),
        );
        expect(top.width, lessThanOrEqualTo(FrameDecorationSpec.maxWidth));
        expect(top.bottom, lessThanOrEqualTo(card.top));
        expect(left.width, HologramFrameDecoration.rimWidth);
        expect(left.right, lessThanOrEqualTo(avatar.left));
        expect(right.left, greaterThan(avatar.right));
        expect(
          find.byKey(const ValueKey('avatar-decoration-holo-hud')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(of: cardFinder, matching: find.byType(RepaintBoundary))
              .last,
        );
        Future<void> screenshot(String name) async {
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File('build/hologram-frame-preview/$name.png');
            file.parent.createSync(recursive: true);
            file.writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }

        if (capture) await screenshot('page-${size.width.toInt()}-still');
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: false);
        await tester.pump();
        await tester.pump();
        if (capture && size.width == 390) {
          for (var frame = 0; frame < 120; frame++) {
            if (frame > 0) {
              await tester.pump(const Duration(microseconds: 66667));
            }
            await screenshot('frames/${frame.toString().padLeft(3, '0')}');
            if (frame == 30 || frame == 75) await screenshot('page-390-$frame');
          }
        } else {
          await tester.pump(const Duration(seconds: 2));
        }
        if (capture) await screenshot('page-${size.width.toInt()}');
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pump();
        final footer = tester.getRect(
          find.byKey(const ValueKey('frame-decoration-bottom')),
        );
        final clearance = shellBarClearance(
          tester.element(find.byKey(const ValueKey('frame-decoration-bottom'))),
        );
        expect(footer.bottom, lessThanOrEqualTo(size.height - clearance + 1));
        if (capture && position.maxScrollExtent > 0) {
          await screenshot('page-${size.width.toInt()}-bottom');
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
