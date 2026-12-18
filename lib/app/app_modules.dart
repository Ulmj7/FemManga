import 'package:go_router/go_router.dart';

import '../core/router/app_module.dart';
import '../features/admin/admin_module.dart';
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
import '../features/premium/premium_module.dart';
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
  });

  final AuthModule auth;
  final MangaModule manga;

  /// Bottom-navigation tabs, left to right.
  ///
  /// Each entry is one tab: its icon and its screens move together, so
  /// swapping two entries swaps the two tabs. Ctrl+click a module to open it.
  List<TabModule> get tabs => [
    HomeModule(
      childRoutes: _homeRoutes,
      searchLocation: MangaRoutes.catalog,
      profileLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
    ),
    CalendarModule(childRoutes: _detailRoutes),
    ReelsModule(childRoutes: _detailRoutes),
    RankModule(childRoutes: _detailRoutes),
    ChatModule(childRoutes: [ProfileModule.route()]),
  ];

  /// Full-screen features outside the tabs.
  List<AppModule> get rootModules => [
    const AdminModule(),
    const ReaderModule(),
    const PremiumModule(),
    const SettingsModule(),
    auth,
    const DebugModule(),
  ];

  /// Manga detail and profile, opened on top of a tab.
  List<RouteBase> get _detailRoutes => [
    MangaDetailModule.route(),
    ProfileModule.route(),
  ];

  /// Home also hosts the catalog and series pages.
  List<RouteBase> get _homeRoutes => [
    ...manga.homeRoutes(
      detailLocation: (id) => MangaDetailRoutes.location(HomeRoutes.home, id),
    ),
    ..._detailRoutes,
  ];
}
