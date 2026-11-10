import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_module.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_routes.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/core/widgets/app_svg_icon.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_routes.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:dollsmanga_mobile_app/features/reader/widgets/episode_like_button.dart';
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
        extraOverrides: [catalogLoaderProvider.overrideWithValue(h.repo)],
      );
  Future<void> drive(WidgetTester tester, Future<void> future) async {
    var complete = false;
    Object? error;
    final waiting = future.then(
      (_) => complete = true,
      onError: (Object e, StackTrace s) {
        error = e;
        complete = true;
      },
    );
    for (var i = 0; i < 100 && !complete; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(complete, isTrue);
    await waiting;
    if (error != null) throw error!;
  }

  testWidgets(
    'genre paging and sort controls use the preferred public endpoints',
    (tester) async {
      final h = harness();
      h.handler = (r) {
        if (r.path.startsWith('genres/')) {
          final page = r.queryParameters['page'] as int;
          return authReply({
            'genre': {
              'id': 'genre-one',
              'slug': 'custom-genre',
              'name': 'Онцгой төрөл',
            },
            'items': [
              for (var n = page == 1 ? 0 : 24; n < (page == 1 ? 24 : 25); n++)
                CatalogHarness.series(id: 'm$n', title: 'Манга $n'),
            ],
            'total': 25,
            'page': page,
            'limit': 24,
            'totalPages': 2,
            'hasNextPage': page < 2,
          });
        }
        return h.respond(r);
      };
      await mount(tester, h);
      await tester.tap(
        find.byKey(const ValueKey('catalog-api-genre-custom-genre')),
      );
      await tester.pumpAndSettle();
      final more = find.byKey(const ValueKey('catalog-load-more'));
      await tester.scrollUntilVisible(
        more,
        500,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('catalog-results-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await Scrollable.ensureVisible(tester.element(more), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        h.calls('genres/custom-genre/series').last.queryParameters['page'],
        2,
      );
      final scrollable = find
          .descendant(
            of: find.byKey(const ValueKey('catalog-results-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('25 манга'), findsOneWidget);
      expect(more, findsNothing);
      await tester.tap(find.byKey(const ValueKey('catalog-series-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сүүлд нэмэгдсэн'));
      await tester.pumpAndSettle();
      expect(h.calls('genres/custom-genre/series').last.queryParameters, {
        'sort': 'latest',
        'page': 1,
        'limit': 24,
      });
      await tester.tap(find.byKey(const ValueKey('catalog-genre-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Төрөл: нэрээр'));
      await tester.pumpAndSettle();
      expect(h.calls('genres').last.queryParameters['sort'], 'name');
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final number in <num>[0, 1.5]) {
    testWidgets(
      'Reader number link $number resolves to its UUID without a second page request',
      (tester) async {
        final h = harness();
        await mount(
          tester,
          h,
          route: ReaderRoutes.byNumber(CatalogHarness.seriesA, number),
        );
        final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
        expect(reader.chapterId, CatalogHarness.episodeA);
        // The fallback chapter title and the number label read the same now
        // that the label is no longer uppercase.
        expect(find.text('Бүлэг $number'), findsAtLeastNWidgets(1));
        const id = CatalogHarness.seriesA;
        expect(h.calls('episodes/series/$id/reader/$number'), hasLength(1));
        const episodeId = CatalogHarness.episodeA;
        expect(h.calls('episodes/$episodeId'), isEmpty);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('Reader-by-number access errors retain the backend message', (
    tester,
  ) async {
    final h = harness();
    h.handler = (r) => r.path.contains('/reader/')
        ? authReply({'message': 'Premium шаардлагатай.'}, status: 403)
        : h.respond(r);
    await mount(
      tester,
      h,
      route: ReaderRoutes.byNumber(CatalogHarness.seriesA, 1.5),
    );
    expect(find.text('Premium шаардлагатай.'), findsOneWidget);
    expect(find.byType(ReaderScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'like tap bursts await one PUT and display its confirmed state/count',
    (tester) async {
      final h = harness();
      await drive(tester, h.auth.login());
      await mount(
        tester,
        h,
        route: ReaderRoutes.location(
          CatalogHarness.seriesA,
          CatalogHarness.episodeA,
        ),
      );
      final response = Completer<ResponseBody>();
      h.handler = (r) =>
          r.path.endsWith('/like') ? response.future : h.respond(r);
      final button = find.byKey(const ValueKey('episode-like-button'));
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
      expect(h.requests.where((r) => r.path.endsWith('/like')), hasLength(1));
      response.complete(
        authReply({
          'episodeId': CatalogHarness.episodeA,
          'seriesId': CatalogHarness.seriesA,
          'liked': true,
          'hasLiked': true,
          'likeCount': 9,
        }),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(EpisodeLikeButton),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is AppSvgIcon &&
                widget.asset == AppIconAssets.likeFilled,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(EpisodeLikeButton),
          matching: find.text('9'),
        ),
        findsOneWidget,
      );
      h.handler = null;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect((h.requests.last.data as Map)['liked'], isFalse);
      expect(
        find.descendant(
          of: find.byType(EpisodeLikeButton),
          matching: find.text('8'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('failed like leaves its previous state and count visible', (
    tester,
  ) async {
    final h = harness();
    await drive(tester, h.auth.login());
    await mount(
      tester,
      h,
      route: ReaderRoutes.location(
        CatalogHarness.seriesA,
        CatalogHarness.episodeA,
      ),
    );
    h.handler = (r) => r.path.endsWith('/like')
        ? authReply({'message': 'Түр хүлээнэ үү.'}, status: 429)
        : h.respond(r);
    await tester.tap(find.byKey(const ValueKey('episode-like-button')));
    await tester.pumpAndSettle();
    expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(EpisodeLikeButton),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppSvgIcon && widget.asset == AppIconAssets.like,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(EpisodeLikeButton),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('live genre controls fit a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = harness();
    await mount(tester, h);
    await tester.tap(
      find.byKey(const ValueKey('catalog-api-genre-custom-genre')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
