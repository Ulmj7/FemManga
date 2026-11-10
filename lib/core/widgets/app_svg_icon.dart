import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

abstract final class AppIconAssets {
  static const chevronLeft = 'assets/icons/reader/chevron-left.svg';
  static const chevronRight = 'assets/icons/reader/chevron-right.svg';
  static const arrowLeft = 'assets/icons/reader/arrow-left.svg';
  static const arrowDown = 'assets/icons/reader/arrow-down.svg';
  static const pause = 'assets/icons/reader/pause.svg';
  static const messageSquare = 'assets/icons/reader/message-square.svg';
  static const moreHorizontal = 'assets/icons/reader/more-horizontal.svg';
  static const moreVertical = 'assets/icons/reader/more-vertical.svg';
  static const bookOpen = 'assets/icons/reader/book-open.svg';
  static const layers = 'assets/icons/reader/layers.svg';
  static const gauge = 'assets/icons/reader/gauge.svg';
  static const check = 'assets/icons/reader/check.svg';
  static const circle = 'assets/icons/reader/circle.svg';
  static const volume = 'assets/icons/reader/volume.svg';
  static const volumeOff = 'assets/icons/reader/volume-off.svg';
  static const like = 'assets/icons/reader/like.svg';
  static const likeFilled = 'assets/icons/reader/like-filled.svg';
  static const heartOutline = 'assets/icons/reader/heart-outline.svg';
  static const heartFilled = 'assets/icons/reader/heart-filled.svg';
  static const messageCircle = 'assets/icons/reader/message-circle.svg';
  static const volumeHigh = 'assets/icons/reader/volume-high.svg';
  static const rankingOutline = 'assets/icons/reader/ranking-outline.svg';
  static const rankingFilled = 'assets/icons/reader/ranking-filled.svg';
}

class AppSvgIcon extends StatelessWidget {
  const AppSvgIcon(
    this.asset, {
    super.key,
    required this.color,
    this.size = 24,
  });

  final String asset;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    asset,
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
