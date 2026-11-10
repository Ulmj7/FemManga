import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/widgets.dart';
import 'hologram_frame.dart';
import 'solar_system_frame.dart';

/// Rendering contract shared by asset and canvas frames. Each piece owns its
/// paint boundary; selecting a different cosmetic replaces only its artwork.
abstract class ProfileFrameDecoration {
  const ProfileFrameDecoration();

  Widget topSliver(BuildContext context);
  Widget bottomSliver(BuildContext context);
  Widget? postsOverlay();
}

/// One piece of frame artwork: a transparent image that dresses the top or the
/// bottom edge of the profile.
class FrameArt {
  const FrameArt(this.asset, {required this.aspect, required this.widthFactor});

  final String asset;

  /// The image's width over its height, so its space is reserved before it has
  /// decoded.
  final double aspect;

  /// Share of the profile's width (at most [FrameDecorationSpec.maxWidth]) the
  /// piece spans; the top band's share of what is left between the posts.
  final double widthFactor;
}

/// A small image on a post, the cap above its shaft or the base under it,
/// sized outright in dp.
class FramePostPart {
  const FramePostPart(this.asset, {required this.width, required this.aspect});

  final String asset;
  final double width;
  final double aspect;
}

/// The lacquered posts down both sides of the profile: a gradient shaft with a
/// cap on top and a base underneath.
class FramePosts {
  const FramePosts({
    required this.width,
    required this.colors,
    required this.cap,
    required this.base,
  });

  /// Width of the shaft. Keep it under the profile content's 16dp margin, so a
  /// post never covers a button or the avatar's decoration.
  final double width;

  /// Across the shaft, from its outer edge to its inner edge.
  final List<Color> colors;

  final FramePostPart cap;
  final FramePostPart base;
}

/// How a frame decoration is put together: artwork above the profile's first
/// section and under its last, and optionally a post down each side. This is
/// the look of the equipped `ProfileCosmeticType.profileFrame`; `ProfileFrame`
/// is the layout, a different thing.
///
/// Everything is static (a few bundled images and a gradient, no animation),
/// so it costs a one-off decode and nothing per frame.
///
/// To add a decoration: cut its images into
/// `assets/images/profile_frames/<name>/`, register it in [frameDecorations],
/// and list it in the cosmetic catalog.
class FrameDecorationSpec extends ProfileFrameDecoration {
  const FrameDecorationSpec({
    required this.top,
    required this.bottom,
    this.posts,
  });

  /// Widest the profile counts as for [top] and [bottom], so a tablet gets a
  /// centred ornament instead of a giant one.
  static const maxWidth = 480.0;

  /// How far the top band's ends slide under the posts, so no sliver of
  /// background shows between the gate and the frame line.
  static const tuck = 3.0;

  final FrameArt top;
  final FrameArt bottom;
  final FramePosts? posts;

  /// Sits above the first section and scrolls away with it, as broad as the
  /// frame line: from the inner edge of one post to the other, its ends [tuck]
  /// under them. It stays above the cover and never covers it.
  @override
  Widget topSliver(BuildContext context) => SliverToBoxAdapter(
    child: _art(
      context,
      top,
      Alignment.topCenter,
      const ValueKey('frame-decoration-top'),
      inset: 2 * ((posts?.width ?? tuck) - tuck),
    ),
  );

  /// Sits under the last section, or at the bottom of the screen when the
  /// sections do not fill it, always clear of the shell's floating tab bar.
  @override
  Widget bottomSliver(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: shellBarClearance(context)),
      child: _art(
        context,
        bottom,
        Alignment.bottomCenter,
        const ValueKey('frame-decoration-bottom'),
      ),
    ),
  );

  /// The posts, fixed to both edges of the screen over the scrolling profile
  /// (a child of a `Stack`); null for a decoration without posts. They never
  /// take a touch.
  @override
  Widget? postsOverlay() {
    final posts = this.posts;
    if (posts == null) return null;
    return Positioned.fill(
      child: IgnorePointer(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Post(
              posts,
              key: const ValueKey('frame-decoration-post-left'),
              outerEdgeFirst: true,
            ),
            _Post(
              posts,
              key: const ValueKey('frame-decoration-post-right'),
              outerEdgeFirst: false,
            ),
          ],
        ),
      ),
    );
  }

  /// Sized outright (not from its constraints) so its height is exact when the
  /// bottom sliver asks for its intrinsic size; a capped `ConstrainedBox`
  /// would leave a gap under long profiles on wide screens.
  static Widget _art(
    BuildContext context,
    FrameArt art,
    Alignment alignment,
    Key key, {
    double inset = 0,
  }) {
    final width =
        art.widthFactor *
        (math.min(MediaQuery.sizeOf(context).width, maxWidth) - inset);
    return Align(
      alignment: alignment,
      child: SizedBox(
        width: width,
        height: width / art.aspect,
        // Its own layer, so scrolling only moves the finished picture.
        child: RepaintBoundary(child: _image(art.asset, key: key)),
      ),
    );
  }
}

Widget _image(String asset, {Key? key}) => Image.asset(
  asset,
  key: key,
  fit: BoxFit.fill,
  filterQuality: FilterQuality.medium,
  excludeFromSemantics: true,
);

class _Post extends StatelessWidget {
  const _Post(this.posts, {super.key, required this.outerEdgeFirst});

  final FramePosts posts;

  /// The shaft's colours run from the screen edge inward: left to right on the
  /// left post, right to left on the right one.
  final bool outerEdgeFirst;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      width: posts.width,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: outerEdgeFirst
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                end: outerEdgeFirst
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                colors: posts.colors,
              ),
            ),
          ),
          _part(posts.cap, top: 0),
          _part(posts.base, bottom: 0),
        ],
      ),
    ),
  );

  Widget _part(FramePostPart part, {double? top, double? bottom}) => Positioned(
    left: (posts.width - part.width) / 2,
    top: top,
    bottom: bottom,
    width: part.width,
    height: part.width / part.aspect,
    child: _image(part.asset),
  );
}

/// Every frame decoration, keyed by its saved cosmetic id. Solar System uses
/// canvas components; Shrine's image measurements come from
/// `tool/build_shrine_frame.py`, with post colours sampled from its photo.
const frameDecorations = <String, ProfileFrameDecoration>{
  'frame.hologram': HologramFrameDecoration(),
  'frame.solar-system': SolarSystemFrameDecoration(),
  'frame.shinto-shrine': FrameDecorationSpec(
    top: FrameArt(
      'assets/images/profile_frames/shrine/top.webp',
      aspect: 601 / 192,
      widthFactor: 1,
    ),
    bottom: FrameArt(
      'assets/images/profile_frames/shrine/bottom.webp',
      aspect: 324 / 96,
      widthFactor: .5087,
    ),
    posts: FramePosts(
      width: 14,
      colors: [
        Color(0xFF8E1003),
        Color(0xFFD50C01),
        Color(0xFFF60A03),
        Color(0xFFFF3B1A),
        Color(0xFFF60A03),
        Color(0xFFE0200B),
      ],
      cap: FramePostPart(
        'assets/images/profile_frames/shrine/post_cap.webp',
        width: 20,
        aspect: 64 / 22,
      ),
      base: FramePostPart(
        'assets/images/profile_frames/shrine/post_base.webp',
        width: 27,
        aspect: 66 / 63,
      ),
    ),
  ),
};
