import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'presentation/premium_screen.dart';
import 'premium_routes.dart';

/// Full-screen Premium plans, opened from Profile and the locked-chapter sheet.
class PremiumModule extends AppModule {
  const PremiumModule();

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: PremiumRoutes.plans,
      builder: (_, _) => const PremiumScreen(),
    ),
  ];
}
