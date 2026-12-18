import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'admin_page.dart';
import 'admin_routes.dart';

class AdminModule extends AppModule {
  const AdminModule();

  @override
  List<RouteBase> get routes => [
    GoRoute(path: AdminRoutes.home, builder: (_, _) => const AdminPage()),
  ];
}
