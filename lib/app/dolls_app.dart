import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_theme.dart';
import '../features/auth/auth_session.dart';
import 'app_modules.dart';
import 'router/app_router.dart';

class DollsApp extends ConsumerStatefulWidget {
  const DollsApp({
    super.key,
    this.modules = const AppModules(),
    this.initialLocation,
  });

  final AppModules modules;

  /// Overrides `AppConfig.initialLocation`, mainly for tests.
  final String? initialLocation;

  @override
  ConsumerState<DollsApp> createState() => _DollsAppState();
}

class _DollsAppState extends ConsumerState<DollsApp> {
  late final GoRouter _router = createRouter(
    session: ref.read(authSessionProvider),
    modules: widget.modules,
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: "Doll’s Manga",
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      routerConfig: _router,
    );
  }
}
