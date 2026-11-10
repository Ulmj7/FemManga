import '../core/router/app_module.dart';
import '../features/auth/auth_module.dart';
import '../features/calendar/calendar_module.dart';
import '../features/chat/chat_module.dart';
import '../features/debug/debug_module.dart';
import '../features/home/home_module.dart';
import '../features/home/home_routes.dart';
import '../features/manga/manga_module.dart';
import '../features/manga/manga_routes.dart';
import '../features/manga_detail/manga_detail_module.dart';
import '../features/manga_detail/manga_detail_routes.dart';
import '../features/profile/profile_module.dart';
import '../features/profile/profile_routes.dart';
import '../features/rank/rank_module.dart';
import '../features/reader/reader_module.dart';
import '../features/reels/reels_module.dart';
import '../features/settings/settings_module.dart';

/// Composition root: which features the app contains and how they connect.
class AppModules {
  const AppModules({
    this.auth = const AuthModule(),
    this.manga = const MangaModule(),
    this.chat = const ChatModule(),
  });

  final AuthModule auth;
  final MangaModule manga;
  final ChatModule chat;

  /// Bottom-navigation tabs, in display order.
  List<TabModule> get tabs => [
    HomeModule(
      childRoutes: [
        ...manga.homeRoutes(
          detailLocation: (id) =>
              MangaDetailRoutes.location(HomeRoutes.home, id),
        ),
        MangaDetailModule.route(),
        ProfileModule.route(),
      ],
      searchLocation: MangaRoutes.catalog,
      profileLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
    ),
    CalendarModule(
      childRoutes: [MangaDetailModule.route(), ProfileModule.route()],
    ),
    ReelsModule(
      childRoutes: [MangaDetailModule.route(), ProfileModule.route()],
    ),
    const RankModule(),
    ChatModule(
      tabPath: chat.tabPath,
      childRoutes: [...chat.childRoutes, ProfileModule.route()],
    ),
  ];

  /// Full-screen features outside the tabs.
  List<AppModule> get rootModules => [
    const ReaderModule(),
    const SettingsModule(),
    auth,
    const DebugModule(),
  ];
}
