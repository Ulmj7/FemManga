import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_routes.dart';
import 'package:dollsmanga_mobile_app/features/home/application/trending_provider.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_trending_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/domain/ranking.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/edge_compressing_carousel.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/ranking_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/weekly_top_manga_overlay.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

const _heading = 'Долоо хоногийн шилдэг 5 манга';

/// Mock catalogue ids and titles. The mock ranking starts with another series,
/// so a list that begins here came from the server.
const _silver = 'silver-song', _silverTitle = 'Мөнгөн сарны дууль';
const _chef = 'royal-chef', _chefTitle = 'Хааны ордны тогооч';
const _heir = 'moonlit-heir', _dragon = 'azure-dragon';
const _neighbor = 'lovely-neighbor', _queen = 'exiled-queen';
const _mockFirst = 'Яагаад хэн ч миний талд байдаггүй юм бэ?';

final _catalog = catalogFromManga(MockMangaRepository.items);

/// The server's answer for [ids], rows named as api-dev sends them.
ResponseBody _week(List<String> ids) => authReply({
  'period': '7d',
  'windowStart': '2026-10-18T18:11:12.165Z',
  'windowEnd': '2026-10-25T18:11:12.165Z',
  'generatedAt': '2026-10-25T18:11:12.165Z',
  'items': [
    for (final (index, id) in ids.indexed)
      {
        'id': id,
        'title': 'Server title $id',
        'thumbnail': null,
        'views': 100,
        'rank': index + 1,
        'periodViews': 50 - index,
      },
  ],
  'total': ids.length,
  'page': 1,
  'limit': 10,
  'totalPages': ids.isEmpty ? 0 : 1,
});

ResponseBody _down() => authReply({
  'status': 'error',
  'message': 'Үйлчилгээ түр ажиллахгүй байна',
  'code': 'SERVICE_UNAVAILABLE',
}, status: 503);

/// The trending endpoint, answering call number `n` (counted from 1) with
/// whatever [reply] says.
class _Server {
  _Server(ResponseBody Function(int call) reply) {
    final dio = createApiDio('https://example.test/api')
      ..httpClientAdapter = AuthAdapter((_) => reply(++calls));
    repository = ApiTrendingRepository(dio);
  }
  late final ApiTrendingRepository repository;
  int calls = 0;
}

/// Home's catalogue loader, reduced to what a pull-to-refresh touches.
class _Loader implements CatalogLoader {
  int refreshes = 0;

  @override
  Future<void> refresh({bool background = false}) async => refreshes++;

  @override
  String? get homeError => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Server> _open(
  WidgetTester tester,
  ResponseBody Function(int call) reply, {
  _Loader? loader,
  CatalogRepository? catalog,
  bool settle = true,
}) async {
  final server = _Server(reply);
  await pumpDollsApp(
    tester,
    catalog: catalog ?? _catalog,
    extraOverrides: [
      trendingRepositoryProvider.overrideWithValue(server.repository),
      if (loader != null) catalogLoaderProvider.overrideWithValue(loader),
    ],
    settle: settle,
  );
  return server;
}

Finder get _section => find.byType(RankingSection);

/// What the Home section was handed, before it keeps the first five.
List<String> _ids(WidgetTester tester) => [
  for (final entry
      in tester.widget<RankingSection>(_section).entries[RankingPeriod.week]!)
    entry.id,
];

Finder _inSection(Finder finder) =>
    find.descendant(of: _section, matching: finder);

Future<void> _pull(WidgetTester tester) async {
  await tester.fling(
    find.byKey(const PageStorageKey('home-scroll')),
    const Offset(0, 300),
    1000,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the weekly strip is the server week, in server order', (
    tester,
  ) async {
    final server = await _open(
      tester,
      (_) => _week([
        _silver,
        _chef,
        'not-in-the-catalogue',
        _heir,
        _dragon,
        _neighbor,
        _queen,
      ]),
    );
    expect(server.calls, 1);
    // A series the catalogue does not have is dropped before the first five
    // are taken, so the sixth server row still fills the fifth card.
    expect(_ids(tester), [_silver, _chef, _heir, _dragon, _neighbor, _queen]);
    expect(
      tester
          .widget<EdgeCompressingCarousel>(
            _inSection(find.byType(EdgeCompressingCarousel)),
          )
          .itemCount,
      5,
    );
    expect(_inSection(find.text(_silverTitle)), findsOneWidget);
    expect(_inSection(find.text(_chefTitle)), findsOneWidget);
    // The card shows the catalogue's own title, like the page it opens.
    expect(find.text('Server title $_silver'), findsNothing);
    expect(_inSection(find.text(_mockFirst)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the intro overlay is decided before the list arrives', (
    tester,
  ) async {
    // Home picks the intro on its first frame; the request cannot be back by
    // then, so with live data the overlay is skipped and only the strip shows.
    await _open(tester, (_) => _week([_silver, _chef, _heir]), settle: false);
    await tester.pumpAndSettle();
    expect(find.byType(WeeklyTopMangaOverlay), findsNothing);
    expect(_ids(tester), [_silver, _chef, _heir]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first card opens the series the server ranked first', (
    tester,
  ) async {
    await _open(tester, (_) => _week([_silver, _chef]));
    await tester.ensureVisible(_section);
    await tester.pumpAndSettle();
    final card = find
        .ancestor(
          of: _inSection(find.text(_silverTitle)),
          matching: find.byType(InkWell),
        )
        .first;
    await tester.tap(find.descendant(of: card, matching: find.byType(Image)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MangaDetailScreen>(find.byType(MangaDetailScreen)).id,
      _silver,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving Home and coming back does not ask again', (
    tester,
  ) async {
    final server = await _open(tester, (_) => _week([_silver, _chef]));
    final router = GoRouter.of(tester.element(_section));
    router.go(CalendarRoutes.location(CalendarSection.all));
    await tester.pumpAndSettle();
    router.go(HomeRoutes.home);
    await tester.pumpAndSettle();
    // Nothing polls: the list changes on pull-to-refresh and retry only.
    expect(server.calls, 1);
    expect(_ids(tester), [_silver, _chef]);
    expect(find.byType(WeeklyTopMangaOverlay), findsNothing);
  });

  testWidgets('an empty week hides the strip instead of showing the demo', (
    tester,
  ) async {
    final server = await _open(tester, (_) => _week([]));
    expect(server.calls, 1);
    expect(find.text(_heading), findsNothing);
    expect(find.text(_mockFirst), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed request hides the strip and Home still loads', (
    tester,
  ) async {
    final server = await _open(tester, (_) => _down());
    // No automatic retry: a 429 or 503 would only be hit again.
    await tester.pump(const Duration(minutes: 1));
    expect(server.calls, 1);
    expect(find.text(_heading), findsNothing);
    expect(find.text('Сүүлд орсон бүлэг'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull to refresh asks for the week again', (tester) async {
    final loader = _Loader();
    final server = await _open(
      tester,
      (call) => _week(call == 1 ? [_silver, _chef] : [_chef, _silver, _heir]),
      loader: loader,
    );
    expect(_ids(tester), [_silver, _chef]);
    expect(server.calls, 1);
    await _pull(tester);
    expect(loader.refreshes, 1);
    expect(server.calls, 2);
    expect(_ids(tester), [_chef, _silver, _heir]);
  });

  testWidgets('retry after an offline start loads the week too', (
    tester,
  ) async {
    final loader = _Loader();
    // The feed failed as well, so Home shows its retry card instead of rows.
    final server = await _open(
      tester,
      (call) => call == 1 ? _down() : _week([_silver, _chef]),
      loader: loader,
      catalog: LocalCatalog(
        manga: _catalog.manga,
        home: const HomeFeedData(state: FeedState.error),
      ),
    );
    expect(find.text(_heading), findsNothing);
    await tester.tap(find.text('Дахин оролдох'));
    await tester.pumpAndSettle();
    expect(loader.refreshes, 1);
    expect(server.calls, 2);
    expect(_ids(tester), [_silver, _chef]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed reload keeps the week that was showing', (
    tester,
  ) async {
    final loader = _Loader();
    final server = await _open(
      tester,
      (call) => call == 1 ? _week([_silver, _chef]) : _down(),
      loader: loader,
    );
    await _pull(tester);
    expect(server.calls, 2);
    expect(loader.refreshes, 1);
    expect(_ids(tester), [_silver, _chef]);
    expect(find.text(_heading), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the live repository the demo strip stays', (
    tester,
  ) async {
    await pumpDollsApp(tester, catalog: _catalog);
    expect(find.text(_heading), findsOneWidget);
    expect(_inSection(find.text(_mockFirst)), findsOneWidget);
  });
}
