import 'package:dollsmanga_mobile_app/features/reels/presentation/watch_meter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('counts only the ticks while the player is playing', (
    tester,
  ) async {
    var playing = true;
    var total = 0;
    await tester.pumpWidget(
      WatchMeter(
        isPlaying: () => playing,
        onWatched: (ms) => total += ms,
        child: const SizedBox(),
      ),
    );

    await tester.pump(const Duration(seconds: 1));
    expect(total, 1000);

    playing = false;
    await tester.pump(const Duration(seconds: 2));
    expect(total, 1000, reason: 'paused, buffering or gone adds nothing');

    playing = true;
    await tester.pump(const Duration(milliseconds: 500));
    expect(total, 1500);
  });

  testWidgets('stops counting when it leaves the tree', (tester) async {
    var total = 0;
    await tester.pumpWidget(
      WatchMeter(
        isPlaying: () => true,
        onWatched: (ms) => total += ms,
        child: const SizedBox(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));

    expect(total, 500);
  });
}
