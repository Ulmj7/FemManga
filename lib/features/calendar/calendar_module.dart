import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'calendar_routes.dart';
import 'calendar_screen.dart';

/// The Calendar icon in the bottom bar and the screen it opens.
final calendarModule = TabModule(
  label: 'Календарь',
  icon: SvgPicture.asset('assets/icons/figma/calendar.svg'),
  selectedIcon: SvgPicture.asset('assets/icons/figma/calendar-active.svg'),
  path: CalendarRoutes.calendar,
  screen: const _CalendarFromAddress(),
);

/// Opens the section named in the address, e.g. `/calendar?section=schedule`.
class _CalendarFromAddress extends StatelessWidget {
  const _CalendarFromAddress();

  @override
  Widget build(BuildContext context) => CalendarScreen(
    section: CalendarSection.fromQuery(
      GoRouterState.of(context).uri.queryParameters['section'],
    ),
  );
}
