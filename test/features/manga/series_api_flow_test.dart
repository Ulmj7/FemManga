import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_module.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/community_harness.dart';
import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  CatalogHarness harness() {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    return h;
  }

  Future<void> open(WidgetTester tester, CatalogHarness h) async {
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await pumpDollsApp(
      tester,
      modules: AppModules(manga: MangaModule(repository: h.repo)),
      initialLocation: MangaRoutes.catalog,
      catalog: h.repo.snapshot,
      extraOverrides: [
        catalogLoaderProvider.overrideWithValue(h.repo),
        catalogScopeProvider.overrideWith((ref) {
          void changed() => ref.invalidateSelf();
          h.repo.addListener(changed);
          ref.onDispose(() => h.repo.removeListener(changed));
          return h.repo.scope;
        }),
      ],
    );
  }

  for (final denied in [false, true]) {
    testWidgets(
      'an access scope change discards the previous catalog; denied=$denied',
      (tester) async {
        final h = harness();
        await open(tester, h);
        expect(find.text('Сарны манга'), findsOneWidget);
        h.handler = (r) => r.path == 'series'
            ? denied
                  ? authReply({
                      'message': 'Унших эрх шаардлагатай.',
                    }, status: 403)
                  : authReply([
                      CatalogHarness.series(
                        id: CatalogHarness.seriesB,
                        title: 'Шинэ эрхийн манга',
                      ),
                    ])
            : h.respond(r);
        h.repo.resetForSession();
        await tester.pumpAndSettle();
        expect(h.calls('series'), hasLength(2));
        expect(find.text('Сарны манга'), findsNothing);
        expect(
          find.text(denied ? 'Унших эрх шаардлагатай.' : 'Шинэ эрхийн манга'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'a late old search cannot reappear after the access scope changes',
    (tester) async {
      final h = harness();
      await open(tester, h);
      final reply = Completer<ResponseBody>();
      var sent = false;
      h.handler = (r) {
        if (r.path == 'series' && r.queryParameters['q'] == 'old') {
          sent = true;
          return reply.future;
        }
        return r.path == 'series'
            ? authReply([
                CatalogHarness.series(
                  id: CatalogHarness.seriesB,
                  title: 'Шинэ эрхийн манга',
                ),
              ])
            : h.respond(r);
      };
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search-field')),
        'old',
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(sent, isTrue);
      h.repo.resetForSession();
      await tester.pumpAndSettle();
      reply.complete(
        authReply([CatalogHarness.series(title: 'Хуучин эрхийн манга')]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Шинэ эрхийн манга'), findsOneWidget);
      expect(find.text('Хуучин эрхийн манга'), findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('catalog-search-field')),
            )
            .controller!
            .text,
        isEmpty,
      );
      expect(h.repo.snapshot.find(CatalogHarness.seriesA), isNull);
    },
  );

  testWidgets(
    'ordinary repository notifications preserve the current query and do not reload',
    (tester) async {
      final h = harness();
      await open(tester, h);
      final search = find.byKey(const ValueKey('catalog-search-field'));
      await tester.enterText(search, 'Moon');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await drive(tester, h.repo.fetchDetail(CatalogHarness.seriesA));
      await tester.pumpAndSettle();
      expect(h.calls('series'), hasLength(2));
      expect(tester.widget<TextField>(search).controller!.text, 'Moon');
      expect(find.text('Сарны манга'), findsOneWidget);
    },
  );

  testWidgets(
    'combined text, genre and status filters use the server search route',
    (tester) async {
      final h = harness();
      await open(tester, h);
      await tester.tap(
        find.byKey(const ValueKey('catalog-api-genre-custom-genre')),
      );
      await tester.pumpAndSettle();
      expect(h.calls('genres/custom-genre/series'), hasLength(1));
      await tester.tap(find.byKey(const ValueKey('catalog-status-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Үргэлжилж буй').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search-field')),
        'server-only description',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(h.calls('series').last.queryParameters, {
        'q': 'server-only description',
        'genre': 'custom-genre',
        'status': 'status-ongoing',
      });
      expect(find.text('Сарны манга'), findsOneWidget);
      expect(h.calls('genres/custom-genre/series'), hasLength(1));
    },
  );
}
