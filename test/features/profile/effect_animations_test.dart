import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_routes.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/profile_cosmetic_catalog.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/effect_animations/effect_animations.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _samurai = 'effect.samurai-fight';
const _test = 'effect.test';
const _testOverlay = ValueKey('effect-animation-test');
const _samuraiOverlay = ValueKey('effect-animation-samurai-fight');
const _probe = ValueKey('probe');

/// Stands in for the real effect so the playback rules can be tested without
/// decoding photographs: records the timeline value of every frame it paints
/// and counts how many runs started and were let go.
class _Fake {
  _Fake({this.stage = .7});

  final double stage;
  final frames = <double>[];
  var started = 0;
  var disposed = 0;

  late final spec = EffectAnimationSpec(
    duration: const Duration(seconds: 10),
    stage: stage,
    start: (context, timeline) async {
      started++;
      return EffectRun(_Painter(timeline, frames), dispose: () => disposed++);
    },
  );
}

class _Painter extends CustomPainter {
  _Painter(this.timeline, this.frames) : super(repaint: timeline);

  final Animation<double> timeline;
  final List<double> frames;

  @override
  void paint(Canvas canvas, Size size) {
    frames.add(timeline.value);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x22FF0000),
    );
  }

  @override
  bool shouldRepaint(covariant _Painter oldDelegate) => false;
}

/// Registers [fake] as [id] for the length of the test.
void _register(String id, _Fake fake) {
  final real = effectAnimations[id];
  effectAnimations[id] = fake.spec;
  addTearDown(() {
    if (real == null) {
      effectAnimations.remove(id);
    } else {
      effectAnimations[id] = real;
    }
  });
}

void _screen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(String id, {bool reduced = false, VoidCallback? onTap}) =>
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: ProfileEffectLayer(
        effectId: id,
        child: GestureDetector(
          key: _probe,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: const SizedBox.expand(),
        ),
      ),
    );

/// The effect loads before it plays, which takes a microtask.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

Future<ui.Image> _raster(
  WidgetTester tester,
  CustomPainter painter,
  Size size,
) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await tester.runAsync(
    () => picture.toImage(size.width.ceil(), size.height.ceil()),
  );
  picture.dispose();
  return image!;
}

void main() {
  test('shop and effect registry list the same effects', () {
    final shop = ProfileCosmeticCatalog.ofType(
      ProfileCosmeticType.profileEffect,
    ).map((item) => item.id).where((id) => id != 'effect.none').toSet();
    expect(effectAnimations.keys.toSet(), shop);
  });

  testWidgets('the samurai paints every moment of its loop at any size', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    final timeline = AnimationController(vsync: tester);
    addTearDown(timeline.dispose);
    expect(effectAnimations[_samurai]!.duration, const Duration(seconds: 10));

    // The photographs decode on the real clock.
    final run = await tester.runAsync(
      () => effectAnimations[_samurai]!.start(context, timeline),
    );
    expect(
      run,
      isNotNull,
      reason: 'the shots in assets/images/profile_effects',
    );
    const sizes = [Size(390, 670), Size(1200, 520), Size(40, 40), Size(1, 1)];
    for (final size in [...sizes, Size.zero]) {
      for (var i = 0; i < 60; i++) {
        timeline.value = i / 60;
        run!.painter.paint(Canvas(ui.PictureRecorder()), size);
      }
    }
    // Measure the rendered output, especially crossfades: two poses must not
    // compound their opacity and cover the profile more than 90%.
    for (final time in [1.0, 1.55, 2.5, 3.1, 3.5, 4.2]) {
      timeline.value = time / 10;
      final image = await _raster(tester, run!.painter, sizes.first);
      final data = await tester.runAsync(image.toByteData);
      var maxAlpha = 0;
      for (var i = 3; i < data!.lengthInBytes; i += 4) {
        if (data.getUint8(i) > maxAlpha) maxAlpha = data.getUint8(i);
      }
      expect(
        maxAlpha,
        inInclusiveRange(228, 231),
        reason: 'opacity at ${time}s',
      );
      // Sky and ground outside the four silhouettes remain transparent.
      expect(data.getUint8((20 * image.width + 20) * 4 + 3), 0);
      expect(
        data.getUint8(((image.height - 2) * image.width + 100) * 4 + 3),
        0,
      );
      image.dispose();
    }
    // The action finishes on its original timing and rests before repeating.
    for (final time in [5.8, 8.0, 9.9]) {
      timeline.value = time / 10;
      final image = await _raster(tester, run!.painter, sizes.first);
      final data = await tester.runAsync(image.toByteData);
      for (var i = 3; i < data!.lengthInBytes; i += 4) {
        expect(data.getUint8(i), 0, reason: 'quiet interval at ${time}s');
      }
      image.dispose();
    }
    run!.dispose!();
  });

  testWidgets('the effect leaves the measured avatar and badge unpainted', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    _register(_test, _Fake());
    final avatarKey = GlobalKey();
    final top = ValueNotifier(80.0);
    addTearDown(top.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileEffectLayer(
          effectId: _test,
          avatarKey: avatarKey,
          child: ValueListenableBuilder<double>(
            valueListenable: top,
            builder: (context, value, _) => Stack(
              children: [
                Positioned(
                  left: 16,
                  top: value,
                  child: SizedBox(key: avatarKey, width: 152, height: 152),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    for (final y in [80.0, 180.0]) {
      top.value = y;
      await tester.pump(const Duration(milliseconds: 100));
      final widget = tester.widget<CustomPaint>(find.byKey(_testOverlay));
      final size = tester.getSize(find.byKey(_testOverlay));
      final image = await _raster(tester, widget.painter!, size);
      final data = await tester.runAsync(image.toByteData);
      int alpha(int x, int y) => data!.getUint8((y * image.width + x) * 4 + 3);
      for (final point in [
        // The decoration can reach the corners of its measured bounds.
        Offset(17, y + 1),
        Offset(167, y + 1),
        Offset(17, y + 151),
        Offset(167, y + 151),
        Offset(92, y + 76),
        Offset(39, y + 76),
        Offset(145, y + 76),
        Offset(92, y + 23),
        Offset(92, y + 129),
        Offset(146, y + 138),
      ]) {
        expect(
          alpha(point.dx.round(), point.dy.round()),
          0,
          reason: 'avatar or presence badge at $point',
        );
      }
      expect(alpha(260, (y + 76).round()), greaterThan(0));
      image.dispose();
    }
  });

  testWidgets('loops every 10 seconds and keeps its clock running', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    await tester.pumpWidget(_app(_test));
    await _settle(tester);
    expect(find.byKey(_testOverlay), findsOneWidget);

    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
    // 12.5s in: still there, and the timeline came back round to the start.
    expect(find.byKey(_testOverlay), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    expect(fake.frames.reduce((a, b) => a > b ? a : b), greaterThan(.9));
    expect(fake.frames.last, lessThan(.4));
    expect(fake.started, 1);
  });

  testWidgets('covers the top 70% of the profile', (tester) async {
    _screen(tester, const Size(390, 844));
    _register(_test, _Fake());
    await tester.pumpWidget(_app(_test));
    await _settle(tester);

    final stage = tester.getRect(find.byKey(_testOverlay));
    final profile = tester.getRect(find.byKey(_probe));
    expect(stage.top, profile.top);
    expect(stage.height, closeTo(profile.height * .7, .5));
  });

  testWidgets('does not play under reduced motion or on a short screen', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    await tester.pumpWidget(_app(_test, reduced: true));
    await _settle(tester);
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(const SizedBox());
    _screen(tester, const Size(844, 390));
    await tester.pumpWidget(_app(_test));
    await _settle(tester);
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    expect(fake.started, 0);
  });

  testWidgets('reduced motion switching on stops it', (tester) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    await tester.pumpWidget(_app(_test));
    await _settle(tester);
    expect(find.byKey(_testOverlay), findsOneWidget);

    await tester.pumpWidget(_app(_test, reduced: true));
    await tester.pump();
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    expect(fake.disposed, fake.started);
  });

  testWidgets('a touch stops it for good and still reaches the profile', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    var taps = 0;
    await tester.pumpWidget(_app(_test, onTap: () => taps++));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(_testOverlay), findsOneWidget);

    await tester.tap(find.byKey(_probe));
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(_testOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    // It stays stopped: no restart on the next cycle.
    await tester.pump(const Duration(seconds: 7));
    expect(find.byKey(_testOverlay), findsNothing);
    expect(fake.started, 1);
    expect(fake.disposed, 1);
  });

  testWidgets('switching the effect off removes it at once', (tester) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    await tester.pumpWidget(_app(_test));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(_testOverlay), findsOneWidget);

    await tester.pumpWidget(_app('effect.none'));
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump();
    expect(fake.disposed, fake.started);
  });

  testWidgets('stops while another route is on top and starts over after', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake();
    _register(_test, fake);
    await tester.pumpWidget(_app(_test));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(_testOverlay), findsOneWidget);

    final navigator = Navigator.of(tester.element(find.byKey(_probe)));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('over')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_testOverlay), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);

    fake.frames.clear();
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(_testOverlay), findsOneWidget);
    // Starts over from the top of the cycle, not where it left off.
    expect(fake.frames.first, lessThan(.1));
    expect(fake.started, 2);
    await tester.pumpWidget(const SizedBox());
    expect(fake.disposed, fake.started);
  });

  testWidgets('the studio applies it, and it plays on the saved profile', (
    tester,
  ) async {
    _screen(tester, const Size(390, 844));
    final fake = _Fake(stage: effectAnimations[_samurai]!.stage);
    _register(_samurai, fake);
    final repository = MockChatRepository();
    final controller = ChatController(repository, autoReply: false);
    addTearDown(controller.dispose);
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(ChatRoutes.chat, 'you'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(repository),
        chatControllerProvider.overrideWithValue(controller),
      ],
    );
    expect(find.byKey(_samuraiOverlay), findsNothing);

    await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
    await tester.pumpAndSettle();
    final category = find.byKey(
      const ValueKey('cosmetic-category-profileEffect'),
    );
    await tester.ensureVisible(category);
    await tester.pumpAndSettle();
    await tester.tap(category);
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('cosmetic-$_samurai'));
    await tester.drag(
      find.byKey(const ValueKey('cosmetic-strip-profileEffect')),
      const Offset(-280, 0),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pump();

    // The draft stays still under reduced motion, even past its own length.
    await tester.pump(const Duration(seconds: 10));
    expect(find.byKey(_samuraiOverlay), findsNothing);
    expect(fake.started, 0);

    // pumpDollsApp forces reduced motion (so the studio can settle); the
    // effect needs real motion once the studio is gone.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(_samuraiOverlay), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The equipped profile effect may now blend across the avatar too.
    final overlay = tester.widget<CustomPaint>(find.byKey(_samuraiOverlay));
    final stage = tester.getRect(find.byKey(_samuraiOverlay));
    final profile = tester.getSize(find.byType(ProfileEffectLayer));
    expect(stage.height, closeTo(profile.height * .85, .5));
    final avatar = tester.getRect(
      find.byKey(const ValueKey('profile-avatar-decoration')),
    );
    final image = await _raster(tester, overlay.painter!, stage.size);
    final data = await tester.runAsync(image.toByteData);
    final point = avatar.center - stage.topLeft;
    final alpha = data!.getUint8(
      (point.dy.round() * image.width + point.dx.round()) * 4 + 3,
    );
    expect(alpha, greaterThan(0), reason: 'effect can overlap the avatar');
    image.dispose();
  });
}
