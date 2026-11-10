import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Explicit user-controlled scrolling; no timer drift or background catch-up.
class ReaderAutoScroll extends ChangeNotifier {
  ReaderAutoScroll({
    required TickerProvider vsync,
    required this.scroll,
    required this.endOffset,
  }) {
    _ticker = vsync.createTicker(_tick);
  }
  final ScrollController scroll;
  final double Function() endOffset;
  late final Ticker _ticker;
  Duration? _previous;
  static const minSpeed = 10.0, maxSpeed = 240.0, defaultSpeed = 40.0;
  static double normalizeSpeed(double value) => value.isFinite
      ? ((value / 5).round() * 5).clamp(minSpeed, maxSpeed).toDouble()
      : defaultSpeed;
  double _speed = defaultSpeed;
  double get speed => _speed;
  set speed(double value) => _speed = normalizeSpeed(value);
  bool get running => _ticker.isActive;
  void start() {
    if (running || !scroll.hasClients || scroll.offset >= endOffset()) return;
    _previous = null;
    _ticker.start();
    notifyListeners();
  }

  void stop() {
    if (!running) return;
    _ticker.stop();
    _previous = null;
    notifyListeners();
  }

  void _tick(Duration elapsed) {
    if (!scroll.hasClients) {
      stop();
      return;
    }
    final previous = _previous;
    _previous = elapsed;
    if (previous == null) return;
    final seconds = ((elapsed - previous).inMicroseconds / 1000000).clamp(
      0.0,
      .1,
    );
    final end = math.min(endOffset(), scroll.position.maxScrollExtent);
    final offset = (scroll.offset + speed * seconds).clamp(
      0.0,
      math.max(0.0, end),
    );
    scroll.jumpTo(offset.toDouble());
    if (offset >= end) stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
