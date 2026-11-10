import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dollsmanga_mobile_app/features/profile/presentation/effect_animations/effect_animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('samurai paints each pose with clear ground around its legs', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SizedBox(key: ValueKey('effect-context'))),
    );
    final spec = effectAnimations['effect.samurai-fight']!;
    final clock = AnimationController(vsync: tester, duration: spec.duration);
    final run = await tester.runAsync(
      () => spec.start(
        tester.element(find.byKey(const ValueKey('effect-context'))),
        clock,
      ),
    );
    expect(run, isNotNull);
    addTearDown(clock.dispose);
    addTearDown(run!.dispose!);

    await tester.runAsync(() async {
      const size = Size(480, 816);
      const capture = String.fromEnvironment('SAMURAI_CAPTURE');
      for (final seconds in [2.5, 3.1, 3.3, 3.5, 4.2]) {
        clock.value = seconds / spec.duration.inSeconds;
        final recorder = ui.PictureRecorder();
        run.painter.paint(Canvas(recorder), size);
        final picture = recorder.endRecording();
        final frame = await picture.toImage(
          size.width.toInt(),
          size.height.toInt(),
        );
        picture.dispose();
        final rgba = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final clearPoints = seconds == 2.5
            ? const [Offset(240, 605)]
            : seconds >= 3.3
            ? const [
                Offset(225, 585),
                Offset(217, 603),
                Offset(156, 689),
                Offset(398, 692),
                Offset(404, 696),
              ]
            : const <Offset>[];
        for (final point in clearPoints) {
          final alpha = rgba.getUint8(
            (point.dy.toInt() * frame.width + point.dx.toInt()) * 4 + 3,
          );
          expect(
            alpha,
            0,
            reason: 'Ground at $point must be clear at ${seconds}s',
          );
        }
        expect(
          rgba.getUint8((450 * frame.width + 240) * 4 + 3),
          greaterThan(200),
          reason: 'Keep the samurai visible at ${seconds}s',
        );
        if (capture.isNotEmpty) {
          final png = await frame.toByteData(format: ui.ImageByteFormat.png);
          final folder = Directory('build/samurai-preview/$capture')
            ..createSync(recursive: true);
          File('${folder.path}/$seconds.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
        frame.dispose();
      }

      // Sample the whole stroke at 60 Hz, including both pose handoffs.
      // A single frame must not jump by more than 11% of a colour channel.
      Uint8List? previous;
      for (var step = 0; step <= 72; step++) {
        clock.value = (2.7 + step / 60) / spec.duration.inSeconds;
        final recorder = ui.PictureRecorder();
        run.painter.paint(Canvas(recorder), const Size(240, 408));
        final picture = recorder.endRecording();
        final frame = await picture.toImage(240, 408);
        picture.dispose();
        final bytes = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
        if (previous != null) {
          var largestChange = 0;
          for (var i = 0; i < bytes.length; i++) {
            final change = (bytes[i] - previous[i]).abs();
            if (change > largestChange) largestChange = change;
          }
          expect(
            largestChange,
            lessThanOrEqualTo(28),
            reason: 'Abrupt pose change at frame $step of the stroke',
          );
        }
        previous = bytes;
        frame.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });
}
