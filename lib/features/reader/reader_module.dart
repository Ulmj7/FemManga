import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_module.dart';
import 'reader_routes.dart';
import 'reader_number_screen.dart';
import 'reader_screen.dart';

/// Reader is a root route without bottom navigation.
class ReaderModule extends AppModule {
  const ReaderModule();

  @override
  List<RouteBase> get routes => [
    GoRoute(
      path: ReaderRoutes.numberPattern,
      builder: (_, state) => ReaderNumberScreen(
        seriesId: state.pathParameters['manga']!,
        number: state.pathParameters['number']!,
        returnTo: state.uri.queryParameters['returnTo'],
      ),
    ),
    GoRoute(
      path: ReaderRoutes.pattern,
      pageBuilder: (_, state) {
        final handoff = state.extra is ReaderHandoff
            ? state.extra! as ReaderHandoff
            : null;
        final child = ReaderScreen(
          mangaId: state.pathParameters['manga']!,
          chapterId: state.pathParameters['chapter']!,
          start: state.uri.queryParameters['start'] == 'true',
          offline: state.uri.queryParameters['offline'] == 'true',
          returnTo: state.uri.queryParameters['returnTo'],
          handoff: handoff,
        );
        return handoff == null
            ? MaterialPage<void>(key: state.pageKey, child: child)
            : NoTransitionPage<void>(key: state.pageKey, child: child);
      },
    ),
  ];
}
