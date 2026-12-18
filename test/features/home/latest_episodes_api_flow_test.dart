import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_routes.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_module.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/community_harness.dart';
import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  testWidgets(
    'latest grid retains all 30 chapter identities and returns from Reader',
    (tester) async {
      final h = CatalogHarness();
      addTearDown(h.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      final episodes = List.generate(
        30,
        (index) => CatalogHarness.episode(
          id: '55555555-5555-4555-8555-${index.toString().padLeft(12, '0')}',
          n: 30 - index,
        ),
      );
      final selected = episodes.last;
      h.handler = (r) => switch (r.path) {
        'episodes/latest' => authReply(episodes),
        'episodes/series/${CatalogHarness.seriesA}' => authReply(episodes),
        _ when r.path == 'episodes/${selected['id']}' => authReply({
          ...selected,
          'pages': CatalogHarness.episode(pages: true)['pages'],
        }),
        _ => h.respond(r),
      };
      await drive(tester, h.repo.refresh());
      await pumpDollsApp(
        tester,
        modules: AppModules(manga: MangaModule(repository: h.repo)),
        catalog: h.repo.snapshot,
        extraOverrides: [catalogLoaderProvider.overrideWithValue(h.repo)],
      );
      final section = find.byWidgetPredicate(
        (w) => w is HomePosterSection && w.title == 'Сүүлд орсон бүлэг',
      );
      final more = find.descendant(
        of: section,
        matching: find.byType(TextButton),
      );
      await Scrollable.ensureVisible(tester.element(more), alignment: 0.2);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      final grid = tester.widget<SliverGrid>(
        find.byKey(const ValueKey('manhwa-grid')),
      );
      expect(grid.delegate.estimatedChildCount, 30);
      expect(find.text('Бүлэг 30'), findsOneWidget);
      final card = find.byKey(ValueKey('calendar-episode-${selected['id']}'));
      await tester.scrollUntilVisible(
        card,
        500,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('calendar-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Бүлэг 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(card);
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
      expect(reader.mangaId, CatalogHarness.seriesA);
      expect(reader.chapterId, selected['id']);
      expect(
        reader.returnTo,
        CalendarRoutes.location(CalendarSection.latestChapters),
      );
      expect(h.calls('episodes/${selected['id']}'), hasLength(1));
      await tester.tap(find.byTooltip('Буцах'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(
        tester.widget<CalendarScreen>(find.byType(CalendarScreen)).section,
        CalendarSection.latestChapters,
      );
    },
  );

  testWidgets(
    'an uncurated latest card opens its own series and episode UUIDs',
    (tester) async {
      final h = CatalogHarness();
      addTearDown(h.dispose);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      final episode = {
        ...CatalogHarness.episode(id: CatalogHarness.episodeB, n: 1.5),
        'seriesId': CatalogHarness.seriesB,
        'series': CatalogHarness.series(
          id: CatalogHarness.seriesB,
          title: 'Хоёр дахь',
        ),
      };
      h.handler = (r) => switch (r.path) {
        'episodes/latest' => authReply([episode]),
        'series/${CatalogHarness.seriesB}' => authReply(episode['series']),
        'episodes/series/${CatalogHarness.seriesB}' => authReply([episode]),
        'episodes/${CatalogHarness.episodeB}' => authReply({
          ...episode,
          'pages': CatalogHarness.episode(pages: true)['pages'],
        }),
        _ => h.respond(r),
      };
      await drive(tester, h.repo.refresh());
      await pumpDollsApp(
        tester,
        modules: AppModules(manga: MangaModule(repository: h.repo)),
        catalog: h.repo.snapshot,
        extraOverrides: [catalogLoaderProvider.overrideWithValue(h.repo)],
      );
      final card = find.byKey(
        const ValueKey(
          'home-poster-Сүүлд орсон бүлэг-${CatalogHarness.episodeB}',
        ),
      );
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
      expect(reader.mangaId, CatalogHarness.seriesB);
      expect(reader.chapterId, CatalogHarness.episodeB);
      expect(h.calls('episodes/${CatalogHarness.episodeB}'), hasLength(1));
      expect(h.calls('episodes/${CatalogHarness.episodeA}'), isEmpty);
    },
  );
}
