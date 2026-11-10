import 'package:go_router/go_router.dart';

import 'manga_detail_routes.dart';
import 'manga_detail_screen.dart';

abstract final class MangaDetailModule {
  /// Detail route mounted under a tab (`<tab>/manga/:id`).
  static GoRoute route() => GoRoute(
    path: MangaDetailRoutes.segment,
    builder: (_, state) => MangaDetailScreen(
      id: state.pathParameters['id']!,
      heroTag: state.uri.queryParameters['hero'],
      openComments: state.uri.queryParameters['tab'] == 'comments',
    ),
  );
}
