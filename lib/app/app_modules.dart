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
import '../features/manga_detail/manga_detail_module.dart';
import '../features/manga_detail/manga_detail_routes.dart';
import '../features/premium/premium_module.dart';
import '../features/profile/profile_module.dart';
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

  /// The bottom-bar icons, left to right.
  ///
  /// Swap two icons: swap their lines.
  /// Add an icon: copy `lib/features/hi/hi_module.dart` and add a line.
  /// Remove an icon: delete its line.
  List<TabModule> get tabs => [
    homeModule,
    calendarModule,
    reelsModule,
    rankModule,
    chatModule,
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

  /// Screens from other features that open inside [tab], so its bottom bar
  /// stays: every tab can open a manga and a profile; Home also has the
  /// catalog.
  List<RouteBase> pagesInside(TabModule tab) => [
    if (tab.path == HomeRoutes.home)
      ...manga.homeRoutes(
        detailLocation: (id) => MangaDetailRoutes.location(HomeRoutes.home, id),
      ),
    MangaDetailModule.route(),
    ProfileModule.route(),
  ];
}
