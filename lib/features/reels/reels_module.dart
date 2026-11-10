import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../core/router/app_module.dart';
import 'reels_routes.dart';
import 'reels_screen.dart';

class ReelsModule extends TabModule {
  const ReelsModule({super.childRoutes});

  @override
  NavigationDestination get destination => NavigationDestination(
    icon: SvgPicture.asset('assets/icons/figma/video-octagon.svg'),
    selectedIcon: SvgPicture.asset(
      'assets/icons/figma/video-octagon-active.svg',
    ),
    label: 'Reel',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: [
      GoRoute(
        path: ReelsRoutes.reels,
        builder: (_, _) => const ReelsScreen(),
        routes: childRoutes,
      ),
    ],
  );
}
