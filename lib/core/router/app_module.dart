import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// A feature that contributes routes to the app router.
///
/// Modules are composed in `lib/app/app_modules.dart`.
abstract class AppModule {
  const AppModule();

  /// Full-screen routes on the root navigator (no bottom navigation).
  List<RouteBase> get routes => const [];
}

/// One icon in the bottom bar and the screen it opens.
///
/// To add an icon: copy `lib/features/hi/hi_module.dart`, fill in the
/// blanks, and put its name in the list in `lib/app/app_modules.dart`.
@immutable
class TabModule {
  const TabModule({
    required this.label,
    required this.icon,
    this.selectedIcon,
    required this.path,
    required this.screen,
    this.pages = const [],
  });

  /// The icon's name, shown when it is held down and read by screen readers.
  final String label;

  /// The icon in the bar.
  final Widget icon;

  /// Optional: the icon while its screen is open. Without it, [icon] is used.
  final Widget? selectedIcon;

  /// The screen's address, such as `/hi`. Every icon needs its own.
  final String path;

  /// The screen the icon opens.
  final Widget screen;

  /// Optional: more screens inside this tab, such as a chat thread.
  final List<RouteBase> pages;
}
