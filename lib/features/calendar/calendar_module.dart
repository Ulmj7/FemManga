import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import '../../core/media/media_player.dart';
import 'calendar_routes.dart';
import 'calendar_screen.dart';

class CalendarModule extends TabModule {
  const CalendarModule({super.childRoutes});

  @override
  NavigationDestination get destination => NavigationDestination(
    icon: SvgPicture.asset('assets/icons/figma/calendar.svg'),
    selectedIcon: SvgPicture.asset('assets/icons/figma/calendar-active.svg'),
    label: 'Календарь',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: [
      GoRoute(
        path: CalendarRoutes.calendar,
        builder: (_, state) => CalendarScreen(
          section: CalendarSection.fromQuery(
            state.uri.queryParameters['section'],
          ),
        ),
        routes: childRoutes,
      ),
    ],
  );
}
