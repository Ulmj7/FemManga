import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_effects.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wearing(String id) => MaterialApp(
  home: ProfileAvatarDecoration(
    assetPath: 'missing.png',
    fallbackLabel: 'A',
    decorationId: id,
  ),
);

/// Rasterises one layer of the Lone Samurai at [progress] and returns the
/// decoration's alpha at a point given in avatar radii from the centre (a 108
/// avatar in its 152 box, so one radius is 54).
Future<int Function(double x, double y)> _alphaMap(
  WidgetTester tester, {
  required bool front,
  required double progress,
}) async {
  const box = 152;
  const r = 54.0;
  final spec = avatarDecorations['avatar.shogun-lord']!;
  final layer = front ? spec.front! : spec.back!;
  final recorder = ui.PictureRecorder();
  layer(
    AlwaysStoppedAnimation(progress),
    108,
  ).paint(Canvas(recorder), const Size.square(box * 1.0));
  final data = await tester.runAsync(() async {
    final image = await recorder.endRecording().toImage(box, box);
    return image.toByteData();
  });
  return (x, y) {
    final px = (box / 2 + x * r).round();
    final py = (box / 2 + y * r).round();
    return data!.getUint8((py * box + px) * 4 + 3);
  };
}

void main() {
  test('shop and decoration registry list the same decorations', () {
    final shop = ProfileCosmeticCatalog.ofType(
      ProfileCosmeticType.avatarDecoration,
    ).map((item) => item.id).where((id) => id != 'avatar.none').toSet();
    expect(avatarDecorations.keys.toSet(), shop);
  });

  test('each decoration is registered under the name the shop shows', () {
    for (final item in ProfileCosmeticCatalog.ofType(
      ProfileCosmeticType.avatarDecoration,
    ).where((item) => item.id != 'avatar.none')) {
      expect(avatarDecorations[item.id]!.label, item.name, reason: item.id);
    }
    expect(avatarDecorations['avatar.shogun-lord']!.label, 'Lone Samurai');
  });

  testWidgets('Lone Samurai is announced by name', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_wearing('avatar.shogun-lord'));
    expect(
      find.bySemanticsLabel('Lone Samurai avatar decoration'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets(
    'Lone Samurai sits on top of the avatar and leaves its face clear',
    (tester) async {
      final alphaAt = await _alphaMap(tester, front: true, progress: 0);
      // From just under the brim down, the avatar is not painted over.
      for (final (x, y) in const [
        (0.0, -.6),
        (0.0, -.15),
        (-.5, 0.0),
        (.5, 0.0),
        (0.0, .45),
        (-.5, .55),
        (.5, .55),
        (0.0, .85),
      ]) {
        expect(alphaAt(x, y), 0, reason: 'face at ($x, $y)');
      }
      // The brim, the dome and both side plates are painted.
      for (final (x, y) in const [
        (0.0, -1.1),
        (.5, -1.35),
        (-.95, -.5),
        (.95, -.5),
      ]) {
        expect(alphaAt(x, y), 255, reason: 'kabuto at ($x, $y)');
      }
    },
  );

  testWidgets(
    'Lone Samurai draws its katana behind the avatar, then slashes in front',
    (tester) async {
      // Drawn: the hilt shows below the avatar, from the layer behind it.
      final hiltBack = await _alphaMap(tester, front: false, progress: .5);
      expect(hiltBack(-.11, 1.08), greaterThan(0), reason: 'hilt behind');
      final hiltFront = await _alphaMap(tester, front: true, progress: .5);
      expect(hiltFront(-.11, 1.08), 0, reason: 'front layer leaves the hilt');

      // Slashing, now in front: the sword, at the far end of its handle, and
      // the light trail, on the part of its arc the blade has already left.
      final slash = await _alphaMap(tester, front: true, progress: .64);
      expect(slash(.2, 1.07), greaterThan(0), reason: 'sword in front');
      expect(slash(1.28, .57), greaterThan(0), reason: 'light trail');

      // At rest there is no katana in either layer.
      final restBack = await _alphaMap(tester, front: false, progress: .18);
      final restFront = await _alphaMap(tester, front: true, progress: .18);
      expect(restBack(-.11, 1.08), 0);
      expect(restFront(.2, 1.07), 0);
      expect(restFront(1.28, .57), 0);
    },
  );

  // Every avatar decoration in the shop must paint a full cycle cleanly.
  for (final id in ProfileCosmeticCatalog.ofType(
    ProfileCosmeticType.avatarDecoration,
  ).map((item) => item.id)) {
    testWidgets('$id paints through a full 4s cycle', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileAvatarDecoration(
            assetPath: 'missing.png',
            fallbackLabel: 'A',
            decorationId: id,
          ),
        ),
      );
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.priority_high_rounded), findsNothing);
    });
  }
}
