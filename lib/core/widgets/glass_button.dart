import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// A long glass pill, ported from the frost surface in liquid-glass-js.
///
/// The web library bends the pixels behind the glass with an SVG filter, which
/// Flutter has no equivalent of, so this keeps the parts that survive the
/// move: a blurred backdrop, a lip of light just inside the top edge, a faint
/// shade inside the bottom one, a hairline, a specular glint that is brightest
/// at the two ends and gone in the middle, and a long soft shadow that only
/// shows outside the glass.
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 48,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  /// The library's own easing for press and label motion.
  static const ease = Cubic(0.165, 0.84, 0.44, 1);

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final radius = widget.height / 2;
    final foreground = Colors.white.withValues(alpha: enabled ? 1 : .45);

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: _pressed ? .98 : 1,
        duration: motion,
        curve: GlassButton.ease,
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: _GlassShadow(radius),
            foregroundPainter: _GlassRim(radius),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: AnimatedContainer(
                  duration: motion,
                  curve: GlassButton.ease,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: _pressed ? .26 : .19),
                        Colors.white.withValues(alpha: _pressed ? .14 : .08),
                      ],
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: widget.onPressed,
                      onHighlightChanged: (value) =>
                          setState(() => _pressed = value),
                      borderRadius: BorderRadius.circular(radius),
                      splashColor: Colors.white.withValues(alpha: .14),
                      highlightColor: Colors.transparent,
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(widget.icon, size: 18, color: foreground),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              widget.label,
                              style: TextStyle(
                                color: foreground,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `0 14px 38px -14px rgb(0 0 0 / 30%)`, painted only outside the glass: seen
/// through a translucent fill a shadow reads as dirt, not depth.
class _GlassShadow extends CustomPainter {
  const _GlassShadow(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shape.outerRect.inflate(120))
          ..addRRect(shape),
      )
      ..drawRRect(
        shape.shift(const Offset(0, 14)).deflate(14),
        Paint()
          ..color = Colors.black.withValues(alpha: .3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 19),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlassShadow old) => old.radius != radius;
}

/// The rim light, drawn over the content so the lip and glint sit on top.
class _GlassRim extends CustomPainter {
  const _GlassRim(this.radius);

  final double radius;

  /// The library's glint runs corner to corner with strength `|2p - 1| ^ 1.5`
  /// along that axis, at roughly half intensity (`127 / 255`): bright at both
  /// ends, none in the middle. A wide pill therefore lights its two caps.
  static final _glint = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      for (var i = 0; i <= 8; i++)
        Colors.white.withValues(
          alpha: .5 * math.pow((i / 4 - 1).abs(), 1.5).toDouble(),
        ),
    ],
    stops: [for (var i = 0; i <= 8; i++) i / 8],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipRRect(shape);
    // `inset 0 1px 1px white 55%` and `inset 0 -1px 1px ink 12%`.
    _innerShadow(canvas, shape, const Offset(0, 1.5), Colors.white, .55);
    _innerShadow(canvas, shape, const Offset(0, -1.5), Colors.black, .12);
    canvas.restore();

    final rim = shape.deflate(.75);
    canvas
      ..drawRRect(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: .1),
      )
      ..drawRRect(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..shader = _glint.createShader(Offset.zero & size),
      );
  }

  /// The sliver of [shape] that [shape] shifted by [offset] fails to cover.
  void _innerShadow(
    Canvas canvas,
    RRect shape,
    Offset offset,
    Color color,
    double alpha,
  ) {
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(shape.outerRect.inflate(40)),
      Path()..addRRect(shape.shift(offset)),
    );
    canvas.drawPath(
      outside,
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
    );
  }

  @override
  bool shouldRepaint(_GlassRim old) => old.radius != radius;
}
