import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../core/router/app_module.dart';
import '../../core/widgets/app_svg_icon.dart';
import 'rank_routes.dart';
import 'rank_screen.dart';

class RankModule extends TabModule {
  const RankModule();

  @override
  NavigationDestination get destination => const NavigationDestination(
    icon: AppSvgIcon(AppIconAssets.rankingOutline, color: Colors.white),
    selectedIcon: AppSvgIcon(AppIconAssets.rankingFilled, color: Colors.white),
    label: 'Rank',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: routes,
  );

  @override
  List<RouteBase> get routes => [
    GoRoute(path: RankRoutes.ranking, builder: (_, _) => const RankScreen()),
  ];
}
