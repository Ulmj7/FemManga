import 'dart:io';
import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/core/widgets.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_frame.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_frame_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_section.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame_decorations/frame_decorations.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _top = ValueKey('frame-decoration-top');
const _bottom = ValueKey('frame-decoration-bottom');
const _postLeft = ValueKey('frame-decoration-post-left');
const _postRight = ValueKey('frame-decoration-post-right');
const _body = ValueKey('body');
const _shrine = 'frame.shinto-shrine';

/// Every user gets the shrine equipped, as a saved loadout would have it.
class _ShrineProfiles implements ProfileRepository {
  const _ShrineProfiles();

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    initialLoadout: const ProfileLoadout(profileFrameId: _shrine),
  );

  @override
  List<ProfileCosmetic> cosmetics() => ProfileCosmeticCatalog.items;
}

/// A frame of one [bodyHeight] section, dressed with [frameId].
Widget _frame(String frameId, {double bodyHeight = 100}) {
  final view = ProfileView.resolve(
    userId: 'u',
    isMe: false,
    accountName: 'Test',
    accountBio: null,
    accountAvatarPath: '',
    isOnline: false,
    profile: null,
    state: ProfileUserState(
      coins: 0,
      ownedIds: const {},
      loadout: ProfileLoadout(profileFrameId: frameId),
      frame: const ProfileFrame([ProfileFrameSection('body')]),
    ),
  );
  return ProviderScope(
    overrides: [
      profileSectionsProvider.overrideWithValue({
        'body': (context, profile) => SliverToBoxAdapter(
          child: SizedBox(key: _body, height: bodyHeight),
        ),
      }),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ProfileFrameView(
          view: view,
          actions: const ProfileFrameActions(),
        ),
      ),
    ),
  );
}

void main() {
  test('shop and frame registry list the same decorations, free for all', () {
    final shop = ProfileCosmeticCatalog.ofType(
      ProfileCosmeticType.profileFrame,
    );
    expect(
      shop.map((item) => item.id).where((id) => id != 'frame.none').toSet(),
      frameDecorations.keys.toSet(),
    );
    expect(shop.every((item) => item.price == 0), isTrue);
  });

  testWidgets('the shrine pieces keep their aspect and a cut-out silhouette', (
    tester,
  ) async {
    final spec = frameDecorations[_shrine]! as FrameDecorationSpec;
    final posts = spec.posts!;
    // Every decoded piece: its aspect, a clear corner, and points that must be
    // solid. Top: the gate's lower beam and the end of both lengthened legs.
    // Bottom: the path. Then the pillar's collar and the black base
    // (tool/build_shrine_frame.py prints these).
    final pieces = [
      (
        spec.top.asset,
        spec.top.aspect,
        const [Offset(301, 127), Offset(145, 184), Offset(457, 184)],
      ),
      (spec.bottom.asset, spec.bottom.aspect, const [Offset(162, 80)]),
      (posts.cap.asset, posts.cap.aspect, const [Offset(32, 11)]),
      (posts.base.asset, posts.base.aspect, const [Offset(33, 31)]),
    ];
    await tester.runAsync(() async {
      for (final (asset, aspect, solid) in pieces) {
        final codec = await ui.instantiateImageCodec(
          (await rootBundle.load(asset)).buffer.asUint8List(),
        );
        final image = (await codec.getNextFrame()).image;
        final rgba = (await image.toByteData())!;
        int alpha(num x, num y) =>
            rgba.getUint8((y.toInt() * image.width + x.toInt()) * 4 + 3);
        expect(
          image.width / image.height,
          closeTo(aspect, .001),
          reason: asset,
        );
        expect(alpha(0, 0), lessThan(16), reason: '$asset corner is clear');
        for (final point in solid) {
          expect(alpha(point.dx, point.dy), 255, reason: '$asset $point');
        }
        image.dispose();
        codec.dispose();
      }
    });
  });

  testWidgets('a decoration wraps the sections; Энгийн adds nothing', (
    tester,
  ) async {
    final spec = frameDecorations[_shrine]! as FrameDecorationSpec;
    await tester.pumpWidget(_frame(_shrine));
    final top = tester.getRect(find.byKey(_top));
    final body = tester.getRect(find.byKey(_body));
    final bottom = tester.getRect(find.byKey(_bottom));
    final screen = tester.getRect(find.byType(Scaffold));
    final bar = shellBarClearance(tester.element(find.byKey(_bottom)));
    expect(top.bottom, lessThanOrEqualTo(body.top));
    expect(body.bottom, lessThanOrEqualTo(bottom.top));
    // Short content: the feet stand just above the shell's floating tab bar.
    expect(bottom.bottom, closeTo(screen.bottom - bar, .01));
    // Wide screens count as FrameDecorationSpec.maxWidth wide, and the gate
    // fills what is left between the posts.
    final inset = 2 * (spec.posts!.width - FrameDecorationSpec.tuck);
    expect(
      top.width,
      closeTo(
        spec.top.widthFactor * (FrameDecorationSpec.maxWidth - inset),
        .5,
      ),
    );
    // A post down each edge of the screen, narrower than the content's 16dp
    // margin, so it never covers a button or the avatar's decoration.
    final left = tester.getRect(find.byKey(_postLeft));
    final right = tester.getRect(find.byKey(_postRight));
    final width = spec.posts!.width;
    expect(
      left,
      Rect.fromLTRB(
        screen.left,
        screen.top,
        screen.left + width,
        screen.bottom,
      ),
    );
    expect(
      right,
      Rect.fromLTRB(
        screen.right - width,
        screen.top,
        screen.right,
        screen.bottom,
      ),
    );
    expect(width, lessThan(16));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_frame('frame.none'));
    expect(find.byKey(_body), findsOneWidget);
    expect(find.byKey(_top), findsNothing);
    expect(find.byKey(_bottom), findsNothing);
    expect(find.byKey(_postLeft), findsNothing);
    expect(find.byKey(_postRight), findsNothing);
  });

  testWidgets('long content scrolls away from the top art to the bottom art', (
    tester,
  ) async {
    await tester.pumpWidget(_frame(_shrine, bodyHeight: 2000));
    expect(find.byKey(_top), findsOneWidget);
    expect(find.byKey(_bottom), findsNothing);
    final postBefore = tester.getRect(find.byKey(_postLeft));

    // Settle, so the overscroll stretch has let go of the geometry.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(_postLeft)),
      postBefore,
      reason: 'posts stay put',
    );
    final body = tester.getRect(find.byKey(_body));
    final bottom = tester.getRect(find.byKey(_bottom));
    expect(find.byKey(_top), findsNothing);
    // Straight after the last section, and at the end of the scroll, clear of
    // the tab bar.
    final bar = shellBarClearance(tester.element(find.byKey(_bottom)));
    expect(bottom.top, closeTo(body.bottom, .01));
    expect(
      bottom.bottom,
      closeTo(tester.getRect(find.byType(Scaffold)).bottom - bar, .01),
    );
  });

  testWidgets(
    'anyone can pick the shrine in the studio, and Энгийн removes it',
    (tester) async {
      // Tall enough that the whole page, bottom art included, is in view.
      tester.view
        ..physicalSize = const Size(1600, 2800)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await pumpDollsApp(
        tester,
        initialLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
        ],
      );
      expect(find.byKey(_top), findsNothing, reason: 'off until picked');

      Future<void> pick(String cosmeticId) async {
        await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('cosmetic-category-profileFrame')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('cosmetic-$cosmeticId')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
        await tester.pumpAndSettle();
      }

      await pick(_shrine);
      for (final key in [_top, _bottom, _postLeft, _postRight]) {
        expect(find.byKey(key), findsOneWidget, reason: '$key once picked');
      }

      await pick('frame.solar-system');
      for (final key in [_top, _bottom, _postLeft, _postRight]) {
        expect(find.byKey(key), findsOneWidget, reason: '$key for solar frame');
      }

      await pick('frame.hologram');
      for (final key in [_top, _bottom, _postLeft, _postRight]) {
        expect(
          find.byKey(key),
          findsOneWidget,
          reason: '$key for hologram frame',
        );
      }

      await pick('frame.none');
      for (final key in [_top, _bottom, _postLeft, _postRight]) {
        expect(find.byKey(key), findsNothing, reason: '$key once removed');
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the real profile page sits under the top art at every width', (
    tester,
  ) async {
    const capture = String.fromEnvironment('FRAME_CAPTURE');
    const sizes = [
      Size(360, 740),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
    ];
    final spec = frameDecorations[_shrine]! as FrameDecorationSpec;
    for (final size in sizes) {
      tester.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await pumpDollsApp(
        tester,
        initialLocation: ProfileRoutes.location(HomeRoutes.home, 'sarnai'),
        extraOverrides: [
          chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          profileRepositoryProvider.overrideWithValue(const _ShrineProfiles()),
        ],
      );
      await tester.runAsync(() async {
        final posts = spec.posts!;
        for (final asset in [
          spec.top.asset,
          spec.bottom.asset,
          posts.cap.asset,
          posts.base.asset,
        ]) {
          await precacheImage(
            AssetImage(asset),
            tester.element(find.byKey(_top)),
          );
        }
      });
      await tester.pump();

      final top = tester.getRect(find.byKey(_top));
      final card = tester.getRect(find.byKey(const ValueKey('profile-card')));
      final avatar = tester.getRect(
        find.byKey(const ValueKey('profile-avatar-decoration')),
      );
      final message = tester.getRect(find.byType(FilledButton));
      final reference = size.width < FrameDecorationSpec.maxWidth
          ? size.width
          : FrameDecorationSpec.maxWidth;
      expect(top.bottom, lessThanOrEqualTo(card.top), reason: 'cover at $size');
      expect(
        top.bottom,
        lessThanOrEqualTo(avatar.top),
        reason: 'avatar at $size',
      );
      final leftPost = tester.getRect(find.byKey(_postLeft));
      final rightPost = tester.getRect(find.byKey(_postRight));
      final tuck = FrameDecorationSpec.tuck;
      final inset = 2 * (spec.posts!.width - tuck);
      expect(
        top.width,
        closeTo(spec.top.widthFactor * (reference - inset), .5),
      );
      if (size.width <= FrameDecorationSpec.maxWidth) {
        // As broad as the frame line: post to post, its ends tucked under them.
        expect(
          top.left,
          closeTo(leftPost.right - tuck, .5),
          reason: 'left end at $size',
        );
        expect(
          top.right,
          closeTo(rightPost.left + tuck, .5),
          reason: 'right end at $size',
        );
      }
      // The posts leave the avatar and the message button alone.
      expect(
        leftPost.right,
        lessThanOrEqualTo(avatar.left),
        reason: 'avatar at $size',
      );
      expect(
        leftPost.right,
        lessThanOrEqualTo(message.left),
        reason: 'button at $size',
      );
      expect(
        rightPost.left,
        greaterThanOrEqualTo(message.right),
        reason: 'button at $size',
      );
      await tester.scrollUntilVisible(
        find.byKey(_bottom),
        150,
        scrollable: find.descendant(
          of: find.byType(ProfileFrameView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      final bottom = tester.getRect(find.byKey(_bottom));
      expect(
        tester.getRect(find.byType(FilledButton)).bottom,
        lessThanOrEqualTo(bottom.top),
        reason: 'feet below the last section at $size',
      );
      // The shell's floating tab bar covers the last stretch of the page: the
      // path stands on its clearance line, or lower when the sections are long.
      final bar = shellBarClearance(tester.element(find.byKey(_bottom)));
      expect(
        bottom.bottom,
        greaterThanOrEqualTo(size.height - bar - .01),
        reason: 'path above the tab bar at $size',
      );
      expect(tester.takeException(), isNull);

      if (capture.isNotEmpty) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('profile-card')),
                matching: find.byType(RepaintBoundary),
              )
              .last,
        );
        await tester.runAsync(() async {
          final shot = await boundary.toImage();
          final png = await shot.toByteData(format: ui.ImageByteFormat.png);
          final folder = Directory('build/shrine-preview/$capture')
            ..createSync(recursive: true);
          File('${folder.path}/page-${size.width.toInt()}.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          shot.dispose();
        });
      }
    }
  });
}
