import 'package:flutter/material.dart';

import '../../core/router/app_module.dart';
import '../../core/widgets/app_svg_icon.dart';
import 'rank_routes.dart';
import 'rank_screen.dart';

/// The Rank icon in the bottom bar and the screen it opens.
final rankModule = TabModule(
  label: 'Rank',
  icon: const AppSvgIcon(AppIconAssets.rankingOutline, color: Colors.white),
  selectedIcon: const AppSvgIcon(
    AppIconAssets.rankingFilled,
    color: Colors.white,
  ),
  path: RankRoutes.ranking,
  screen: const RankScreen(),
);
