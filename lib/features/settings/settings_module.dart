import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../core/router/app_module.dart';
import 'settings_routes.dart';
import 'settings_screen.dart';

class SettingsModule extends TabModule {
  const SettingsModule({super.childRoutes});

  @override
  NavigationDestination get destination => const NavigationDestination(
    icon: Icon(Icons.settings_outlined),
    label: 'Тохиргоо',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: routes,
  );

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: SettingsRoutes.settings,
      builder: (_, _) => const SettingsScreen(),
      routes: childRoutes,
    ),
  ];
}
