import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/core/widgets/catalog_load_state.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_module.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_routes.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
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

  Future<void> open(WidgetTester tester, CatalogHarness h) async {
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await pumpDollsApp(
      tester,
      modules: AppModules(manga: MangaModule(repository: h.repo)),
      initialLocation: MangaDetailRoutes.location(
        '/home',
        CatalogHarness.seriesA,
      ),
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

  const detailPath = 'series/${CatalogHarness.seriesA}';

  testWidgets(
    'a detail outage shows backend text and retries only when requested',
    (tester) async {
      final h = harness();
      h.handler = (r) => r.path == detailPath
          ? authReply({
              'message': 'Үйлчилгээ түр ажиллахгүй байна.',
            }, status: 503)
          : h.respond(r);
      await open(tester, h);
      expect(find.text('Үйлчилгээ түр ажиллахгүй байна.'), findsOneWidget);
      expect(h.calls(detailPath), hasLength(1));
      await tester.pump(const Duration(minutes: 1));
      expect(h.calls(detailPath), hasLength(1));
      h.handler = null;
      await tester.tap(find.text('Дахин оролдох'));
      await tester.pumpAndSettle();
      expect(find.text('Үйлчилгээ түр ажиллахгүй байна.'), findsNothing);
      expect(find.text('Сарны манга'), findsWidgets);
      expect(h.calls(detailPath), hasLength(2));
    },
  );

  testWidgets(
    'an access change hides cached detail while loading and respects a new denial',
    (tester) async {
      final h = harness();
      await open(tester, h);
      expect(find.text('Сарны манга'), findsWidgets);
      final reply = Completer<ResponseBody>();
      var sent = false;
      h.handler = (r) {
        if (r.path == detailPath) {
          sent = true;
          return reply.future;
        }
        return h.respond(r);
      };
      h.repo.resetForSession();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(sent, isTrue);
      expect(find.byType(CatalogLoadState), findsOneWidget);
      expect(find.text('Сарны манга'), findsNothing);
      reply.complete(
        authReply({'message': 'Унших эрх шаардлагатай.'}, status: 403),
      );
      await tester.pumpAndSettle();
      expect(find.text('Унших эрх шаардлагатай.'), findsOneWidget);
      expect(find.text('Сарны манга'), findsNothing);
      expect(h.repo.cachedDetail(CatalogHarness.seriesA), isNull);
      expect(h.calls(detailPath), hasLength(2));
    },
  );

  testWidgets(
    'a detail chapter card opens the UUID from the separate chapter endpoint',
    (tester) async {
      final h = harness();
      await open(tester, h);
      final scrollable = find
          .descendant(
            of: find.byType(MangaDetailScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      final tab = find.byKey(const ValueKey('detail-tab-chapters'));
      await tester.scrollUntilVisible(tab, 300, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      final chapter = find.text('БҮЛЭГ 15');
      await tester.scrollUntilVisible(chapter, 300, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(chapter);
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
      expect(reader.mangaId, CatalogHarness.seriesA);
      expect(reader.chapterId, CatalogHarness.episodeB);
      expect(h.calls('episodes/${CatalogHarness.episodeB}'), hasLength(1));
    },
  );
}
