import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// A feature that contributes routes to the app router.
///
/// Modules are composed in `lib/app/app_modules.dart`.
abstract class AppModule {
  const AppModule();

  /// Full-screen routes on the root navigator (no bottom navigation).
  List<RouteBase> get routes => const [];
}

/// A feature that owns one bottom-navigation tab.
abstract class TabModule extends AppModule {
  const TabModule({this.childRoutes = const []});

  /// Routes of other features that the app nests under this tab's root
  /// (e.g. manga detail), so they keep the tab's navigation stack.
  final List<RouteBase> childRoutes;

  NavigationDestination get destination;

  StatefulShellBranch get branch;
}
