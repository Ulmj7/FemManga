import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'settings_routes.dart';
import 'settings_screen.dart';

/// Full-screen Settings, opened from Profile (not a bottom tab).
class SettingsModule extends AppModule {
  const SettingsModule();

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: SettingsRoutes.settings,
      builder: (_, _) => const SettingsScreen(),
    ),
  ];
}
