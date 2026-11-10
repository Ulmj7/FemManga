import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../core/router/floating_tab_layout.dart';

/// Shared measurements keep the source story and native timeline in sync.
abstract final class ReelFooterLayout {
  static const coverWidth = 64.0;
  static const coverHeight = 88.0;
  static const titleSize = 18.0;
  static const titleHeight = 1.25;
  static const descriptionSize = 13.0;
  static const descriptionHeight = 1.4;
  static const descriptionGap = 6.0;
  static const verticalPadding = 8.0;
  static const progressHeight = 24.0;
  static const progressGap = 0.0;
  static const headerTopPadding = 16.0;
  static const headerTitleSize = 16.0;
  static const headerTitleHeight = 1.3;
  static const headerMinimumHeight = 48.0;
  static const actionGap = 12.0;
  static const actionRailHeight = 108.0;

  static double headerHeight(BuildContext context) => math.max(
    headerMinimumHeight,
    MediaQuery.textScalerOf(context).scale(headerTitleSize) * headerTitleHeight,
  );

  static double headerBottomInset(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      headerTopPadding +
      headerHeight(context);

  static double sourceHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final textHeight =
        scaler.scale(titleSize) * titleHeight * 2 +
        descriptionGap +
        scaler.scale(descriptionSize) * descriptionHeight * 2;
    return (math.max(coverHeight, textHeight) + verticalPadding * 2)
        .ceilToDouble();
  }

  static double sourceBottomInset(BuildContext context) =>
      progressBottomInset(context) + progressHeight + progressGap;

  static double progressBottomInset(BuildContext context) =>
      FloatingTabLayout.contentBottomInset(context) -
      FloatingTabLayout.contentGap;

  static double actionsBottomInset(BuildContext context) =>
      sourceBottomInset(context) + sourceHeight(context) + actionGap;

  static bool compact(BuildContext context, double viewportHeight) {
    final available =
        viewportHeight -
        headerBottomInset(context) -
        16 -
        actionsBottomInset(context);
    return viewportHeight < 600 || available < actionRailHeight;
  }
}
