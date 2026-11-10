import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../core/router/app_module.dart';
import 'chat_routes.dart';
import 'presentation/chat_list_page.dart';
import 'presentation/chat_thread_page.dart';
import 'presentation/community_info_page.dart';
import 'presentation/community_media_page.dart';
import 'presentation/community_members_page.dart';
import 'presentation/community_room_page.dart';
import 'presentation/community_search_page.dart';
import 'presentation/group_members_page.dart';

/// Chat tab: group list, thread and member screens. Profile routes are
/// nested by the app (`AppModules`) so chat never imports profile screens.
class ChatModule extends TabModule {
  const ChatModule({super.childRoutes, this.tabPath = ChatRoutes.chat});

  final String tabPath;

  @override
  NavigationDestination get destination => NavigationDestination(
    icon: SvgPicture.asset('assets/icons/figma/send.svg'),
    selectedIcon: SvgPicture.asset('assets/icons/figma/send-active.svg'),
    label: 'Чат',
  );

  @override
  StatefulShellBranch get branch => StatefulShellBranch(
    observers: [MediaNavigationObserver()],
    routes: [
      GoRoute(
        path: ChatRoutes.chat,
        builder: (_, _) => ChatListPage(tabPath: tabPath),
        routes: [
          GoRoute(
            path: ChatRoutes.threadSegment,
            builder: (_, state) => ChatThreadPage(
              conversationId: state.pathParameters['id']!,
              tabPath: tabPath,
            ),
            routes: [
              GoRoute(
                path: ChatRoutes.membersSegment,
                builder: (_, state) => GroupMembersPage(
                  conversationId: state.pathParameters['id']!,
                  tabPath: tabPath,
                ),
              ),
            ],
          ),
          GoRoute(
            path: ChatRoutes.communitySegment,
            builder: (_, state) => CommunityRoomPage(
              communityId: state.pathParameters['id']!,
              tabPath: tabPath,
            ),
            routes: [
              GoRoute(
                path: ChatRoutes.infoSegment,
                builder: (_, state) => CommunityInfoPage(
                  communityId: state.pathParameters['id']!,
                  tabPath: tabPath,
                ),
              ),
              GoRoute(
                path: ChatRoutes.membersSegment,
                builder: (_, state) => CommunityMembersPage(
                  communityId: state.pathParameters['id']!,
                  tabPath: tabPath,
                ),
              ),
              GoRoute(
                path: ChatRoutes.mediaSegment,
                builder: (_, state) => CommunityMediaPage(
                  communityId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ChatRoutes.nicknamesSegment,
                builder: (_, state) => CommunityNicknamesPage(
                  communityId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ChatRoutes.searchSegment,
                builder: (_, state) => CommunitySearchPage(
                  communityId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          ...childRoutes,
        ],
      ),
    ],
  );
}
