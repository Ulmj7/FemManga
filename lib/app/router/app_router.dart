import 'package:go_router/go_router.dart';

import '../../core/media/media_player.dart';
import '../../features/auth/auth_routes.dart';
import '../../features/auth/auth_session.dart';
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
    initialLocation: initialLocation ?? AppConfig.initialLocation,
    refreshListenable: session.changes,
    redirect: (_, state) {
      final isAuthRoute = const {
        AuthRoutes.login,
        AuthRoutes.register,
        AuthRoutes.forgotPassword,
        AuthRoutes.verifyResetCode,
        AuthRoutes.resetPassword,
      }.contains(state.uri.path);
      return session.signedOut && !isAuthRoute ? AuthRoutes.login : null;
    },
    observers: [MediaNavigationObserver()],
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(
          shell: shell,
          destinations: [for (final tab in tabs) tab.destination],
        ),
        branches: [for (final tab in tabs) tab.branch],
      ),
      for (final module in modules.rootModules) ...module.routes,
    ],
  );
}
