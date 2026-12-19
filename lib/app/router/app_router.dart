import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../features/admin/admin_routes.dart';
import '../../features/auth/auth_routes.dart';
import '../../features/auth/auth_session.dart';
import '../../features/home/home_routes.dart';
import '../app_config.dart';
import '../app_modules.dart';
import '../shell/app_shell.dart';

/// Builds the router from feature modules. Add features in [AppModules].
GoRouter createRouter({
  required AuthSession session,
  AppModules modules = const AppModules(),
  String? initialLocation,
}) {
  final tabs = modules.tabs;
  return GoRouter(
    initialLocation:
        initialLocation ??
        (session.isAdmin ? AdminRoutes.home : AppConfig.initialLocation),
    refreshListenable: session.changes,
    redirect: (_, state) {
      final isAuthRoute = const {
        AuthRoutes.login,
        AuthRoutes.register,
        AuthRoutes.forgotPassword,
        AuthRoutes.verifyResetCode,
        AuthRoutes.resetPassword,
      }.contains(state.uri.path);
      if (session.signedOut && !isAuthRoute) return AuthRoutes.login;
      if (state.uri.path == AdminRoutes.home && !session.isAdmin) {
        return HomeRoutes.home;
      }
      return null;
    },
    observers: [MediaNavigationObserver()],
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell, tabs: tabs),
        branches: [
          for (final tab in tabs)
            StatefulShellBranch(
              observers: [MediaNavigationObserver()],
              routes: [
                GoRoute(
                  path: tab.path,
                  builder: (_, _) => tab.screen,
                  routes: [...tab.pages, ...modules.pagesInside(tab)],
                ),
              ],
            ),
        ],
      ),
      for (final module in modules.rootModules) ...module.routes,
    ],
  );
}
