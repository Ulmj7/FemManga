import 'dart:math' as math;

import 'package:flutter/material.dart';

const commentSkinOpacity = .84;
const commentShimmerDuration = Duration(milliseconds: 2400);

class CommentSkin {
  const CommentSkin(
    this.asset, {
    required this.textBounds,
    required this.homeAvatarBounds,
    required this.homeOrnamentBounds,
    this.sourceWidth = 1599,
    this.homeOverlayWidth = 1599,
    this.foreground = const Color(0xFF242C48),
  });

  final String asset;
  final Rect textBounds;

  /// Tight native-pixel avatar bounds at alpha >= 4/255; right/bottom exclusive.
  final Rect homeAvatarBounds;
  final Rect homeOrnamentBounds;
  final double sourceWidth;
  final double homeOverlayWidth;
  final Color foreground;
  static const sourceHeight = 984.0;

  Rect get centerSlice =>
      Rect.fromLTRB(textBounds.left, 0, textBounds.right, sourceHeight);

  String get assetPath => 'assets/images/reader_comments/$asset';
  String get homeOverlayAssetPath =>
      'assets/images/reader_comments/home-${asset.substring(0, asset.length - 4)}-overlay.png';
  Size get homeOverlaySize => Size(homeOverlayWidth, sourceHeight);
}

const commentSkins = {
  1: CommentSkin(
    'kayena-simple-v4.png',
    textBounds: Rect.fromLTRB(660, 270, 1290, 720),
    homeAvatarBounds: Rect.fromLTRB(71, 277, 620, 778),
    homeOrnamentBounds: Rect.fromLTRB(1263, 447, 1571, 793),
  ),
  2: CommentSkin(
    'raphael-simple-v4.png',
    textBounds: Rect.fromLTRB(660, 270, 1300, 740),
    homeAvatarBounds: Rect.fromLTRB(93, 310, 601, 812),
    homeOrnamentBounds: Rect.fromLTRB(1307, 498, 1581, 814),
    foreground: Colors.white,
  ),
  4: CommentSkin(
    'siche-crystal-slipper.png',
    textBounds: Rect.fromLTRB(760, 320, 1220, 720),
    homeAvatarBounds: Rect.fromLTRB(41, 274, 764, 804),
    homeOrnamentBounds: Rect.fromLTRB(1239, 380, 1583, 812),
    homeOverlayWidth: 1598,
  ),
  6: CommentSkin(
    'siche-mint-butterfly.png',
    textBounds: Rect.fromLTRB(770, 320, 1200, 720),
    homeAvatarBounds: Rect.fromLTRB(55, 285, 732, 783),
    homeOrnamentBounds: Rect.fromLTRB(1212, 404, 1572, 780),
  ),
  7: CommentSkin(
    'ruby-bellflower.png',
    textBounds: Rect.fromLTRB(720, 270, 1290, 720),
    homeAvatarBounds: Rect.fromLTRB(50, 272, 671, 797),
    homeOrnamentBounds: Rect.fromLTRB(1272, 404, 1576, 800),
    sourceWidth: 1598,
  ),
  10: CommentSkin(
    'juvelian-rose-ribbon.png',
    textBounds: Rect.fromLTRB(780, 270, 1210, 720),
    homeAvatarBounds: Rect.fromLTRB(45, 269, 738, 794),
    homeOrnamentBounds: Rect.fromLTRB(1204, 455, 1587, 811),
  ),
  11: CommentSkin(
    'max-ruby-sword.png',
    textBounds: Rect.fromLTRB(660, 255, 1290, 730),
    homeAvatarBounds: Rect.fromLTRB(41, 262, 601, 788),
    homeOrnamentBounds: Rect.fromLTRB(1270, 466, 1588, 800),
    foreground: Colors.white,
  ),
  12: CommentSkin(
    'regis-songbird.png',
    textBounds: Rect.fromLTRB(680, 255, 1260, 730),
    homeAvatarBounds: Rect.fromLTRB(37, 254, 614, 791),
    homeOrnamentBounds: Rect.fromLTRB(1252, 459, 1599, 803),
  ),
};

CommentSkin commentSkinForId(String id) {
  var index = 0;
  for (final unit in id.codeUnits) {
    index = (index * 31 + unit) % commentSkins.length;
  }
  return commentSkins.values.elementAt(index);
}

enum CommentSkinPart { avatar, ornament }

/// Stretches only the clean colour field, without the pill's transparent edges.
class CommentSkinField extends StatelessWidget {
  const CommentSkinField({
    super.key,
    required this.skin,
    required this.fallbackColor,
  });

  final CommentSkin skin;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: commentSkinOpacity,
    child: _CommentSkinCrop(
      assetPath: skin.assetPath,
      sourceSize: Size(skin.sourceWidth, CommentSkin.sourceHeight),
      sourceRect: skin.textBounds,
      fit: BoxFit.fill,
      fallbackColor: fallbackColor,
    ),
  );
}

/// Each transparent foreground sprite is fitted independently of the card.
class CommentSkinOverlay extends StatelessWidget {
  const CommentSkinOverlay({super.key, required this.skin, required this.part});

  final CommentSkin skin;
  final CommentSkinPart part;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: commentSkinOpacity,
    child: _CommentSkinCrop(
      assetPath: skin.homeOverlayAssetPath,
      sourceSize: skin.homeOverlaySize,
      sourceRect: part == CommentSkinPart.avatar
          ? skin.homeAvatarBounds
          : skin.homeOrnamentBounds,
      fit: BoxFit.contain,
    ),
  );
}

class _CommentSkinCrop extends StatelessWidget {
  const _CommentSkinCrop({
    required this.assetPath,
    required this.sourceSize,
    required this.sourceRect,
    required this.fit,
    this.fallbackColor,
  });

  final String assetPath;
  final Size sourceSize;
  final Rect sourceRect;
  final BoxFit fit;
  final Color? fallbackColor;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: FittedBox(
      fit: fit,
      child: SizedBox(
        width: sourceRect.width,
        height: sourceRect.height,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: -sourceRect.left,
                top: -sourceRect.top,
                width: sourceSize.width,
                height: sourceSize.height,
                child: Image.asset(
                  assetPath,
                  scale: 1,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => fallbackColor == null
                      ? const SizedBox.expand()
                      : ColoredBox(color: fallbackColor!),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Paints only the background; callers keep text and hit targets above it.
class CommentSkinBackground extends StatelessWidget {
  const CommentSkinBackground({
    super.key,
    required this.skin,
    required this.fallback,
    this.stretchField = false,
  });

  final CommentSkin skin;
  final BoxDecoration fallback;
  final bool stretchField;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: commentSkinOpacity,
    child: LayoutBuilder(
      builder: (context, bounds) {
        if (!stretchField) {
          return Image.asset(
            skin.assetPath,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => DecoratedBox(decoration: fallback),
          );
        }
        // Keep slice coordinates and cache keys at the native PNG resolution.
        final imageScale = CommentSkin.sourceHeight / bounds.maxHeight;
        return FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: bounds.maxWidth * imageScale,
            height: CommentSkin.sourceHeight,
            child: Image.asset(
              skin.assetPath,
              scale: 1,
              centerSlice: skin.centerSlice,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => DecoratedBox(
                decoration: fallback.copyWith(
                  borderRadius: BorderRadius.circular(25 * imageScale),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// The same sweep and stars are used by reader bubbles and Home cards.
class CommentShimmer extends StatelessWidget {
  const CommentShimmer({
    super.key,
    required this.progress,
    required this.sparkleBounds,
    required this.child,
    this.sparkleScale = 1,
    this.sweepOpacity = 48 / 255,
  });

  final double progress;
  final Rect sparkleBounds;
  final Widget child;
  final double sparkleScale, sweepOpacity;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _CommentSparklePainter(
      progress,
      sparkleBounds,
      sparkleScale,
    ),
    child: ShaderMask(
      // Preserve the child's alpha, including the PNG's transparent margins.
      blendMode: BlendMode.srcATop,
      shaderCallback: (bounds) =>
          LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              Colors.white.withValues(alpha: sweepOpacity),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromLTWH(
              bounds.left - bounds.width * .5 + bounds.width * 2 * progress,
              bounds.top,
              bounds.width * .5,
              bounds.height,
            ),
          ),
      child: child,
    ),
  );
}

class _CommentSparklePainter extends CustomPainter {
  const _CommentSparklePainter(this.progress, this.bounds, this.scale);

  final double progress, scale;
  final Rect bounds;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || bounds.isEmpty) return;
    const points = [Offset(.18, .25), Offset(.8, .45), Offset(.42, .88)];
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var i = 0; i < points.length; i++) {
      final phase = math.sin((progress * 2 - i / 3) * math.pi);
      final glow = phase * phase;
      final radius = (1.1 + glow * 1.5) * scale;
      final centre = Offset(
        bounds.left + bounds.width * points[i].dx,
        bounds.top + bounds.height * points[i].dy,
      );
      canvas.drawCircle(
        centre,
        radius * 1.8,
        Paint()
          ..color = Colors.white.withValues(alpha: .04 + glow * .08)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * scale),
      );
      final star = Path()
        ..moveTo(centre.dx, centre.dy - radius)
        ..lineTo(centre.dx + radius * .25, centre.dy - radius * .25)
        ..lineTo(centre.dx + radius, centre.dy)
        ..lineTo(centre.dx + radius * .25, centre.dy + radius * .25)
        ..lineTo(centre.dx, centre.dy + radius)
        ..lineTo(centre.dx - radius * .25, centre.dy + radius * .25)
        ..lineTo(centre.dx - radius, centre.dy)
        ..lineTo(centre.dx - radius * .25, centre.dy - radius * .25)
        ..close();
      canvas.drawPath(
        star,
        Paint()..color = Colors.white.withValues(alpha: .12 + glow * .4),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CommentSparklePainter oldDelegate) =>
      progress != oldDelegate.progress ||
      bounds != oldDelegate.bounds ||
      scale != oldDelegate.scale;
}
