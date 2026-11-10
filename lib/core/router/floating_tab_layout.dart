import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Geometry shared by the floating shell and content rendered underneath it.
abstract final class FloatingTabLayout {
  static const height = 64.0;
  static const bottomOffset = 8.0;
  static const minimumBottomPadding = 12.0;
  static const contentGap = 16.0;

  static double contentBottomInset(BuildContext context) =>
      height +
      bottomOffset +
      contentGap +
      math.max(MediaQuery.paddingOf(context).bottom, minimumBottomPadding);
}
