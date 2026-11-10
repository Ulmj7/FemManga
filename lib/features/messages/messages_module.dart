import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import '../../core/media/media_player.dart';
import 'messages_routes.dart';
import 'message_screen.dart';

class MessageModule extends TabModule {
  const MessageModule();

  @override
  NavigationDestination get destination => NavigationDestination(
    icon: SvgPicture.asset('assets/icons/figma/send.svg'),
    selectedIcon: SvgPicture.asset('assets/icons/figma/send-active.svg'),
    label: 'Мессеж',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: [
      GoRoute(
        path: MessageRoutes.messages,
        builder: (_, _) => const MessageScreen(),
      ),
    ],
  );
}
