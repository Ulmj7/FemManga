import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog_loader.dart';
import 'data/mock_manga_repository.dart';
import 'domain/manga_repository.dart';
import 'manga_routes.dart';
import 'presentation/catalog/catalog_page.dart';

class MangaModule {
  const MangaModule({this.repository = const MockMangaRepository()});

  static const homeRoute = MangaRoutes.home;
  static const catalogRoute = MangaRoutes.catalog;

  final MangaRepository repository;

  /// Routes nested under the Home tab. [detailLocation] maps a manga id to
  /// the host app's detail page.
  List<RouteBase> homeRoutes({
    required String Function(String id) detailLocation,
  }) => [
    GoRoute(
      path: MangaRoutes.catalogSegment,
      builder: (context, _) => Consumer(
        builder: (context, ref, _) => CatalogPage(
          key: ValueKey(ref.watch(catalogScopeProvider)),
          repository: repository,
          autoRefresh: ref.watch(catalogAutoRefreshProvider),
          onMangaSelected: (id) => context.push(detailLocation(id)),
        ),
      ),
    ),
  ];
}
