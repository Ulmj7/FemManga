import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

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

/// The Chat icon in the bottom bar, the group list it opens, and the
/// thread and member screens inside it. Profiles are added by the app
/// (`AppModules.pagesInside`), so chat never imports profile screens.
final chatModule = TabModule(
  label: 'Чат',
  icon: SvgPicture.asset('assets/icons/figma/send.svg'),
  selectedIcon: SvgPicture.asset('assets/icons/figma/send-active.svg'),
  path: ChatRoutes.chat,
  screen: const ChatListPage(),
  pages: [
    GoRoute(
      path: ChatRoutes.threadSegment,
      builder: (_, state) =>
          ChatThreadPage(conversationId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: ChatRoutes.membersSegment,
          builder: (_, state) =>
              GroupMembersPage(conversationId: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(
      path: ChatRoutes.communitySegment,
      builder: (_, state) =>
          CommunityRoomPage(communityId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: ChatRoutes.infoSegment,
          builder: (_, state) =>
              CommunityInfoPage(communityId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: ChatRoutes.membersSegment,
          builder: (_, state) =>
              CommunityMembersPage(communityId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: ChatRoutes.mediaSegment,
          builder: (_, state) =>
              CommunityMediaPage(communityId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: ChatRoutes.nicknamesSegment,
          builder: (_, state) =>
              CommunityNicknamesPage(communityId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: ChatRoutes.searchSegment,
          builder: (_, state) =>
              CommunitySearchPage(communityId: state.pathParameters['id']!),
        ),
      ],
    ),
  ],
);
