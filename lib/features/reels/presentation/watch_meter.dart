import 'dart:async';

import 'package:flutter/widgets.dart';

/// Counts how long [child] is really playing, for as long as it is mounted.
///
/// Every [tick] it asks [isPlaying]; a paused, buffering or absent player adds
/// nothing, so time is never counted for a video nobody is watching.
class WatchMeter extends StatefulWidget {
  const WatchMeter({
    super.key,
    required this.isPlaying,
    required this.onWatched,
    required this.child,
  });

  static const tick = Duration(milliseconds: 250);

  final bool Function() isPlaying;
  final void Function(int milliseconds) onWatched;
  final Widget child;

  @override
  State<WatchMeter> createState() => _WatchMeterState();
}

class _WatchMeterState extends State<WatchMeter> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(WatchMeter.tick, (_) {
      if (widget.isPlaying()) widget.onWatched(WatchMeter.tick.inMilliseconds);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
