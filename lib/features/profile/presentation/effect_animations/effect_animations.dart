import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../hologram/holo_palette.dart';

part 'hologram_sync.dart';
part 'samurai_fight.dart';
part 'samurai_shots.dart';
part 'shooting_stars.dart';

/// How a profile effect is put together: a looping painter that covers the top
/// [stage] of the profile and repeats every [duration] while the profile is
/// open.
///
/// To add an effect: write its painter in a new part file, register it in
/// [effectAnimations], and list it in the cosmetic catalog.
class EffectAnimationSpec {
  const EffectAnimationSpec({
    required this.duration,
    required this.start,
    this.stage = .7,
    this.minScreenHeight = 600,
    this.protectAvatar = false,
  });

  /// One cycle.
  final Duration duration;

  /// Share of the profile's height, from the top, that the effect covers.
  final double stage;

  /// Screens shorter than this (a phone on its side) skip the effect.
  final double minScreenHeight;

  /// Keep the avatar, its decoration and presence clear in the profile renderer.
  final bool protectAvatar;

  /// Loads what the effect needs and returns what to draw, or null when it
  /// cannot run. [timeline] runs 0..1 over [duration], then starts again.
  final Future<EffectRun?> Function(
    BuildContext context,
    Animation<double> timeline,
  )
  start;
}

/// What a started effect draws, and how to let go of what it loaded.
class EffectRun {
  const EffectRun(this.painter, {this.dispose});

  final CustomPainter painter;

  /// Releases what the painter loaded; called once it is off screen.
  final VoidCallback? dispose;
}

/// Every profile effect, keyed by cosmetic id.
final effectAnimations = <String, EffectAnimationSpec>{
  'effect.hologram-sync': EffectAnimationSpec(
    duration: _HologramSyncPainter.cycle,
    start: _HologramSyncPainter.start,
    stage: .9,
    minScreenHeight: 0,
    protectAvatar: true,
  ),
  'effect.shooting-stars': EffectAnimationSpec(
    duration: _ShootingStarsPainter.cycle,
    start: _ShootingStarsPainter.start,
    stage: .95,
    minScreenHeight: 0,
    protectAvatar: true,
  ),
  'effect.samurai-fight': EffectAnimationSpec(
    duration: _SamuraiFightPainter.cycle,
    start: _SamuraiFightPainter.start,
    stage: .85,
  ),
};

/// Plays the equipped effect over [child], on a loop, while the profile is
/// open. It starts when the profile opens and when the effect is equipped; it
/// waits while another route (the studio) is on top and starts over
/// when the profile is back; it does not play under reduced motion or on
/// short screens. It never blocks input: any touch ends it with a quick fade
/// (until the profile is opened again) and still reaches [child].
class ProfileEffectLayer extends StatefulWidget {
  const ProfileEffectLayer({
    super.key,
    required this.effectId,
    required this.child,
    this.avatarKey,
    this.replay = 0,
  });

  final String effectId;
  final Widget child;
  final int replay;

  /// The avatar, decoration and presence badge to exclude from the effect.
  final GlobalKey? avatarKey;

  @override
  State<ProfileEffectLayer> createState() => _ProfileEffectLayerState();
}

class _ProfileEffectLayerState extends State<ProfileEffectLayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller = AnimationController(vsync: this);
  final _stageKey = GlobalKey();

  /// Wants to play as soon as it can.
  bool _pending = false;

  /// Loading what the effect needs.
  bool _starting = false;
  bool _skipped = false;

  /// Bumped whenever a start in flight is no longer wanted.
  int _generation = 0;

  /// Non-null while the effect is on screen. Kept across rebuilds so the
  /// painter's caches survive.
  EffectRun? _run;
  bool _foreground = true;
  bool _tickerEnabled = true;

  EffectAnimationSpec? get _spec => effectAnimations[widget.effectId];

  @override
  void initState() {
    super.initState();
    _pending = _spec != null;
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (_run != null) {
      // The studio opened over the profile: stop, and start over when
      // it is back on top. Reduced motion switched on: stop for good.
      if (ModalRoute.isCurrentOf(context) == false) {
        _halt(pending: true);
      } else if (MediaQuery.disableAnimationsOf(context)) {
        _halt(pending: false);
      }
    }
    _syncClock();
    _maybePlay();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncClock();
    if (_foreground) _maybePlay();
  }

  void _syncClock() {
    if (_run == null) return;
    if (_foreground && _tickerEnabled && !_skipped) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void didUpdateWidget(covariant ProfileEffectLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effectId == widget.effectId &&
        oldWidget.replay == widget.replay) {
      return;
    }
    _halt(pending: _spec != null);
    _maybePlay();
  }

  Future<void> _maybePlay() async {
    final spec = _spec;
    if (!_pending || spec == null || _run != null || _starting) return;
    if (!_foreground || !_tickerEnabled) return;
    if (ModalRoute.isCurrentOf(context) == false) return;
    _pending = false;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.sizeOf(context).height < spec.minScreenHeight) {
      return;
    }
    _starting = true;
    final generation = ++_generation;
    EffectRun? run;
    try {
      run = await spec.start(context, _controller);
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'profile effect',
        ),
      );
    }
    _starting = false;
    if (!mounted || generation != _generation) {
      run?.dispose?.call();
      // A newly selected effect may have been waiting for the previous load.
      if (mounted && _pending) _maybePlay();
      return;
    }
    if (ModalRoute.isCurrentOf(context) == false) {
      // The sheet opened while it was loading.
      run?.dispose?.call();
      _pending = true;
      return;
    }
    // Preferences or lifecycle can change while an asset-based effect loads.
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.sizeOf(context).height < spec.minScreenHeight) {
      run?.dispose?.call();
      return;
    }
    if (!_foreground || !_tickerEnabled) {
      run?.dispose?.call();
      _pending = true;
      return;
    }
    if (run == null) return;
    setState(() {
      _run = run;
      _skipped = false;
    });
    // From the top of the cycle: repeat() would carry on from wherever the
    // clock was stopped.
    _controller
      ..duration = spec.duration
      ..value = 0
      ..repeat();
  }

  /// Stops the effect and lets go of what it loaded. Call from build-phase
  /// callbacks as is; elsewhere inside `setState`.
  void _halt({required bool pending}) {
    _generation++;
    _controller.stop();
    final run = _run;
    _run = null;
    _skipped = false;
    _pending = pending;
    if (run?.dispose case final dispose?) {
      // The painter may be on screen for one more frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => dispose());
    }
  }

  void _skip() {
    if (_run == null || _skipped) return;
    setState(() => _skipped = true);
  }

  void _finish() {
    if (!mounted || _run == null || !_skipped) return;
    setState(() => _halt(pending: false));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _controller.dispose();
    _run?.dispose?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    final slug = widget.effectId.replaceFirst('effect.', '');
    // The child keeps its place whether or not the effect is showing, so
    // starting or ending it never resets the profile's scroll position.
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (run != null)
          Positioned.fill(
            // Sees every touch to end the effect, yet lets it through.
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _skip(),
              child: AnimatedOpacity(
                opacity: _skipped ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                onEnd: _finish,
                child: IgnorePointer(
                  child: FractionallySizedBox(
                    heightFactor: _spec?.stage ?? .7,
                    alignment: Alignment.topCenter,
                    child: RepaintBoundary(
                      key: _stageKey,
                      child: CustomPaint(
                        key: ValueKey('effect-animation-$slug'),
                        painter: widget.avatarKey == null
                            ? run.painter
                            : _AvatarSafePainter(
                                run.painter,
                                widget.avatarKey!,
                                _stageKey,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Measures the avatar during paint so the exclusion follows the laid-out
/// header, including different screen sizes and programmatic scrolling.
class _AvatarSafePainter extends CustomPainter {
  _AvatarSafePainter(this.painter, this.avatarKey, this.stageKey)
    : super(repaint: painter);

  final CustomPainter painter;
  final GlobalKey avatarKey;
  final GlobalKey stageKey;

  @override
  void paint(Canvas canvas, Size size) {
    final avatar = avatarKey.currentContext?.findRenderObject();
    final stage = stageKey.currentContext?.findRenderObject();
    if (avatar is RenderBox &&
        stage is RenderBox &&
        avatar.attached &&
        stage.attached &&
        avatar.hasSize &&
        stage.hasSize) {
      final origin = stage.localToGlobal(Offset.zero);
      final rect = (avatar.localToGlobal(Offset.zero) - origin) & avatar.size;
      // Enclose the entire decorated avatar, including its corners and badge.
      final clearRadius = rect.size.center(Offset.zero).distance + 12;
      final featherRadius = clearRadius + 28;
      canvas.saveLayer(Offset.zero & size, Paint());
      painter.paint(canvas, size);
      // Fully clear the avatar, decoration and presence dot, then ease the
      // artwork back in over 28 pixels so the protected area has no box edge.
      canvas.drawCircle(
        rect.center,
        featherRadius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader =
              RadialGradient(
                colors: const [Colors.white, Colors.white, Color(0x00FFFFFF)],
                stops: [0, clearRadius / featherRadius, 1],
              ).createShader(
                Rect.fromCircle(center: rect.center, radius: featherRadius),
              ),
      );
      canvas.restore();
    }
    // Wait for measurable avatar geometry before painting over the profile.
  }

  @override
  bool shouldRepaint(covariant _AvatarSafePainter oldDelegate) =>
      oldDelegate.painter != painter ||
      oldDelegate.avatarKey != avatarKey ||
      oldDelegate.stageKey != stageKey;
}
