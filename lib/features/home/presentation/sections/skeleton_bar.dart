import 'package:flutter/material.dart';

import '../../../../core/app_theme.dart';

class SkeletonBar extends StatelessWidget {
  const SkeletonBar({super.key, this.width = 64, this.height = 10});
  final double width, height;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.raised,
      borderRadius: BorderRadius.circular(5),
    ),
  );
}
