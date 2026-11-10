import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../core/router/app_module.dart';
import 'home_routes.dart';
import 'presentation/home_page.dart';

class HomeModule extends TabModule {
  const HomeModule({
    super.childRoutes,
    this.searchLocation,
    this.profileLocation,
  });

  final String? searchLocation, profileLocation;

  @override
  NavigationDestination get destination => NavigationDestination(
    icon: SvgPicture.asset('assets/icons/figma/home.svg'),
    selectedIcon: SvgPicture.asset('assets/icons/figma/home-active.svg'),
    label: 'Нүүр',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: [
      GoRoute(
        path: HomeRoutes.home,
        builder: (_, _) => CatalogHome(
          searchLocation: searchLocation,
          profileLocation: profileLocation,
        ),
        routes: childRoutes,
      ),
    ],
  );
}
