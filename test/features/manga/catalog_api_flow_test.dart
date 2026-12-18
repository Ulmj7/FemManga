import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_routes.dart';
import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_module.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_routes.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_routes.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  Future<void> mount(WidgetTester tester, CatalogHarness h, {String? route}) =>
      pumpDollsApp(
        tester,
        modules: AppModules(manga: MangaModule(repository: h.repo)),
        initialLocation: route ?? MangaRoutes.catalog,
        catalog: h.repo.snapshot,
        extraOverrides: [catalogLoaderProvider.overrideWithValue(h.repo)],
      );

  testWidgets('live search shows server genre names and status labels', (
    tester,
  ) async {
    final h = harness();
    await mount(tester, h);
    expect(find.text('Сарны манга'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('catalog-api-genre-custom-genre')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('catalog-api-genre-custom-genre')),
    );
    await tester.pumpAndSettle();
    expect(h.calls('genres/custom-genre/series').single.queryParameters, {
      'sort': 'popular',
      'page': 1,
      'limit': 24,
    });
    await tester.tap(find.byKey(const ValueKey('catalog-status-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дууссан').last);
    await tester.pumpAndSettle();
    expect(
      h.calls('series').last.queryParameters['status'],
      'status-completed',
    );
    expect(find.text('Илэрц олдсонгүй'), findsOneWidget);
    expect(find.text('Каталог хоосон байна'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'typing debounces to one API search including a one-character query',
    (tester) async {
      final h = harness();
      await mount(tester, h);
      final search = find.byKey(const ValueKey('catalog-search-field'));
      await tester.enterText(search, 'a');
      await tester.pump(const Duration(milliseconds: 150));
      await tester.enterText(search, 'ab');
      await tester.pump(const Duration(milliseconds: 150));
      await tester.enterText(search, '星');
      expect(h.calls('series'), hasLength(1));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(h.calls('series'), hasLength(2));
      expect(h.calls('series').last.queryParameters['q'], '星');
      expect(find.text('Нэрээр хайхын тулд 2 тэмдэгт бичнэ үү'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('catalog shows a server 429 message and retries', (tester) async {
    final h = harness();
    h.handler = (r) => r.path == 'series'
        ? authReply({'message': 'Түр хүлээнэ үү.'}, status: 429)
        : h.respond(r);
    await mount(tester, h);
    expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);
    h.handler = null;
    await tester.tap(find.text('Дахин оролдох'));
    await tester.pumpAndSettle();
    expect(find.text('Сарны манга'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a detail deep link fetches the server without a startup catalog row',
    (tester) async {
      final h = harness();
      await mount(
        tester,
        h,
        route: MangaDetailRoutes.location('/home', CatalogHarness.seriesA),
      );
      expect(h.calls('series/${CatalogHarness.seriesA}'), hasLength(1));
      expect(
        h.calls('episodes/series/${CatalogHarness.seriesA}'),
        hasLength(1),
      );
      expect(find.text('Сарны манга'), findsWidgets);
      expect(find.text('Серверийн тайлбар'), findsWidgets);
      expect(find.textContaining('mock үнэлгээ'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('detail 404 shows the server message and permits retry', (
    tester,
  ) async {
    final h = harness();
    h.handler = (r) => r.path == 'series/${CatalogHarness.seriesA}'
        ? authReply({'message': 'Энэ манга олдсонгүй.'}, status: 404)
        : h.respond(r);
    await mount(
      tester,
      h,
      route: MangaDetailRoutes.location('/home', CatalogHarness.seriesA),
    );
    expect(find.text('Энэ манга олдсонгүй.'), findsOneWidget);
    h.handler = null;
    await tester.tap(find.text('Дахин оролдох'));
    await tester.pumpAndSettle();
    expect(find.text('Сарны манга'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Home latest card opens the actual selected episode ID', (
    tester,
  ) async {
    final h = harness();
    var completed = false;
    final refresh = h.repo.refresh().whenComplete(() => completed = true);
    for (var i = 0; i < 100 && !completed; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(completed, isTrue);
    await refresh;
    await mount(tester, h, route: '/home');
    final row = find.byWidgetPredicate(
      (w) => w is HomePosterSection && w.title == 'Сүүлд орсон бүлэг',
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final card = find.byKey(
      const ValueKey(
        'home-poster-Сүүлд орсон бүлэг-${CatalogHarness.episodeB}',
      ),
    );
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(
      tester.widget<ReaderScreen>(find.byType(ReaderScreen)).chapterId,
      CatalogHarness.episodeB,
    );
    expect(h.calls('episodes/${CatalogHarness.episodeB}'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('an unloaded next chapter is fetched when selected in Reader', (
    tester,
  ) async {
    final h = harness();
    await mount(
      tester,
      h,
      route: ReaderRoutes.location(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
      ),
    );
    final ref = ProviderScope.containerOf(
      tester.element(find.byType(ReaderScreen)),
    );
    ref.read(localStateProvider).preference('continuousReader', false);
    await tester.pumpAndSettle();
    final next = find.byTooltip('Дараагийн бүлэг');
    expect(next, findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ReaderScreen>(find.byType(ReaderScreen)).chapterId,
      CatalogHarness.episodeB,
    );
    const episodeId = CatalogHarness.episodeB;
    expect(h.calls('episodes/$episodeId'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'denied episode access shows the server message without demo pages',
    (tester) async {
      final h = harness();
      const episodeId = CatalogHarness.episodeA;
      h.handler = (r) => r.path == 'episodes/$episodeId'
          ? authReply({'message': 'Унших эрх шаардлагатай.'}, status: 403)
          : h.respond(r);
      await mount(
        tester,
        h,
        route: ReaderRoutes.location(CatalogHarness.seriesA, episodeId),
      );
      expect(find.text('Унших эрх шаардлагатай.'), findsOneWidget);
      expect(
        h.repo.snapshot
            .find(CatalogHarness.seriesA)
            ?.chapters
            .every((c) => c.pages.isEmpty),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
