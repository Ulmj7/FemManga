import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/widgets.dart';
import '../hologram/holo_palette.dart';
import '../solar_system/solar_planet.dart';

part 'boxer.dart';
part 'haunted.dart';
part 'holo_hud.dart';
part 'lone_samurai.dart';
part 'love_beam.dart';
part 'mad.dart';
part 'money_neko.dart';
part 'portal_bros.dart';
part 'sleepy_puppy.dart';
part 'solar_king.dart';

/// Builds a decoration painter for an avatar of [avatarSize], driven by
/// [animation] (one 4s cycle, 0..1).
typedef AvatarDecorationPainter = CustomPainter Function(
  Animation<double> animation,
  double avatarSize,
);

/// How an avatar decoration is put together: an optional painter behind the
/// avatar, an optional painter in front of it, and the avatar's border colour.
///
/// To add a decoration: write its painter in a new part file (extending
/// [_DecorationPainter]), register it in [avatarDecorations], and list it in
/// the cosmetic catalog.
class AvatarDecorationSpec {
  const AvatarDecorationSpec({
    required this.label,
    required this.border,
    this.back,
    this.front,
  });

  /// Human-readable name, used for accessibility.
  final String label;
  final Color border;
  final AvatarDecorationPainter? back;
  final AvatarDecorationPainter? front;
}

/// Every avatar decoration, keyed by cosmetic id.
final avatarDecorations = <String, AvatarDecorationSpec>{
  'avatar.mad': AvatarDecorationSpec(
    label: 'Mad',
    border: const Color(0xFFE33B46),
    back: (a, s) => _MadPainter(a, s, front: false),
    front: (a, s) => _MadPainter(a, s, front: true),
  ),
  'avatar.solar-king': AvatarDecorationSpec(
    label: 'Solar King',
    border: const Color(0xFFFFB627),
    back: (a, s) => _SolarSystemPainter(a, s, front: false),
    front: (a, s) => _SolarSystemPainter(a, s, front: true),
  ),
  'avatar.portal-bros': const AvatarDecorationSpec(
    label: 'Portal Bros',
    border: Color(0xFF45C23A),
    front: _PortalPainter.new,
  ),
  // The id is from before the rename to Lone Samurai; it is the stored key.
  'avatar.shogun-lord': AvatarDecorationSpec(
    label: 'Lone Samurai',
    border: const Color(0xFFB8322F),
    back: (a, s) => _LoneSamuraiPainter(a, s, front: false),
    front: (a, s) => _LoneSamuraiPainter(a, s, front: true),
  ),
  'avatar.haunted': AvatarDecorationSpec(
    label: 'Haunted',
    border: const Color(0xFF8C939C),
    back: (a, s) => _HauntPainter(a, s, front: false),
    front: (a, s) => _HauntPainter(a, s, front: true),
  ),
  'avatar.love-beam': const AvatarDecorationSpec(
    label: 'Love Beam',
    border: Color(0xFFF06C8A),
    front: _LoveBeamPainter.new,
  ),
  'avatar.money-neko': AvatarDecorationSpec(
    label: 'Money Neko',
    border: const Color(0xFFF3B23C),
    back: (a, s) => _NekoPainter(a, s, front: false),
    front: (a, s) => _NekoPainter(a, s, front: true),
  ),
  'avatar.sleepy-puppy': const AvatarDecorationSpec(
    label: 'Sleepy Puppy',
    border: Color(0xFFB47A42),
    front: _PuppyPainter.new,
  ),
  'avatar.holo-hud': const AvatarDecorationSpec(
    label: 'Holo HUD',
    border: HoloPalette.cyan,
    front: _HudPainter.new,
  ),
  'avatar.boxer': const AvatarDecorationSpec(
    label: 'Boxer',
    border: Color(0xFFC62828),
    front: _BoxerPainter.new,
  ),
};

/// Base for decoration painters: repaints straight from the animation (no
/// widget rebuilds per frame) and shares the cycle helpers.
abstract class _DecorationPainter extends CustomPainter {
  const _DecorationPainter(this.animation, this.avatarSize)
    : super(repaint: animation);

  final Animation<double> animation;
  final double avatarSize;

  /// Position in the 4s cycle, 0..1.
  double get progress => animation.value;

  /// Progress through the [from]..[to] slice of the cycle, clamped to 0..1.
  double _seg(double from, double to) =>
      ((progress - from) / (to - from)).clamp(0.0, 1.0);

  @override
  bool shouldRepaint(covariant _DecorationPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.avatarSize != avatarSize;
}

class ProfileAvatarDecoration extends StatefulWidget {
  const ProfileAvatarDecoration({
    super.key,
    required this.assetPath,
    required this.fallbackLabel,
    required this.decorationId,
    this.size = 108,
    this.isOnline = false,
  });

  static const cycle = Duration(seconds: 4);

  final String assetPath;
  final String fallbackLabel;
  final String decorationId;
  final double size;
  final bool isOnline;

  @override
  State<ProfileAvatarDecoration> createState() =>
      _ProfileAvatarDecorationState();
}

class _ProfileAvatarDecorationState extends State<ProfileAvatarDecoration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: ProfileAvatarDecoration.cycle,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant ProfileAvatarDecoration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.decorationId != widget.decorationId) _syncMotion();
  }

  void _syncMotion() {
    if (widget.decorationId == 'avatar.none' ||
        MediaQuery.disableAnimationsOf(context)) {
      _controller
        ..stop()
        ..value = .18;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spec = avatarDecorations[widget.decorationId];
    // The avatar photo gets its own layer so decoration frames don't repaint
    // it; painters repaint from the controller without rebuilding widgets.
    final avatar = Center(
      child: RepaintBoundary(child: _avatar(borderColor: spec?.border)),
    );
    if (spec == null) {
      return SizedBox.square(dimension: _extent, child: avatar);
    }
    Widget layer(AvatarDecorationPainter painter) => Positioned.fill(
      child: CustomPaint(painter: painter(_controller, widget.size)),
    );
    final slug = widget.decorationId.replaceFirst('avatar.', '');
    return Semantics(
      label: '${spec.label} avatar decoration',
      child: RepaintBoundary(
        child: SizedBox.square(
          key: ValueKey('avatar-decoration-$slug'),
          dimension: _extent,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (spec.back case final back?) layer(back),
              avatar,
              if (spec.front case final front?) layer(front),
            ],
          ),
        ),
      ),
    );
  }

  double get _extent => widget.size + 44;

  Widget _avatar({Color? borderColor}) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: borderColor ?? Colors.transparent,
      boxShadow: borderColor == null
          ? null
          : [
              BoxShadow(
                color: borderColor.withValues(alpha: .3),
                blurRadius: 12,
              ),
            ],
    ),
    child: UserAvatar(
      widget.assetPath,
      size: widget.size - 6,
      isOnline: widget.isOnline,
      fallbackLabel: widget.fallbackLabel,
    ),
  );
}
