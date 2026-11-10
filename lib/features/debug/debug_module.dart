import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'debug_routes.dart';
import 'debug_states_screen.dart';

/// Developer-only UI state gallery; absent from release navigation.
class DebugModule extends AppModule {
  const DebugModule();

  @override
  List<RouteBase> get routes => [
    if (kDebugMode)
      GoRoute(
        path: DebugRoutes.states,
        builder: (_, _) => const DebugStatesScreen(),
      ),
  ];
}
