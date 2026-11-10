import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_routes.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_dolls_app.dart';

void main() {
  for (final width in [360.0, 390.0, 768.0, 1024.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final section in [
        CalendarSection.all,
        CalendarSection.latestChapters,
        CalendarSection.schedule,
      ]) {
        testWidgets('Calendar ${section.name} fits at $width with text $scale', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pumpDollsApp(
            tester,
            initialLocation: CalendarRoutes.location(section),
            catalog: catalogFromManga(MockMangaRepository.items),
          );
          final grid = tester.widget<SliverGrid>(
            find.byKey(const ValueKey('manhwa-grid')),
          );
          final schedule = section == CalendarSection.schedule;
          expect(grid.delegate.estimatedChildCount, schedule ? 1 : 15);
          final delegate =
              grid.gridDelegate as SliverGridDelegateWithMaxCrossAxisExtent;
          expect(delegate.maxCrossAxisExtent, 210);
          expect(delegate.mainAxisSpacing, 18);
          expect(delegate.crossAxisSpacing, 10);
          final tile = find.byKey(
            ValueKey(
              'calendar-manga-${schedule ? 'cloud-guardian' : 'moonlit-heir'}',
            ),
          );
          final bounds = tester.getRect(tile);
          final cover = find
              .descendant(of: tile, matching: find.byType(AspectRatio))
              .first;
          expect(tester.widget<AspectRatio>(cover).aspectRatio, 2 / 3);
          expect(tester.getSize(cover).width, closeTo(bounds.width, .01));
          if (scale == 1) {
            expect(delegate.mainAxisExtent, isNull);
            expect(bounds.width / bounds.height, closeTo(.52, .0001));
          }
          // The long scheduled title and release date must both stay in the tile.
          for (final text
              in find
                  .descendant(of: tile, matching: find.byType(Text))
                  .evaluate()) {
            expect(
              tester
                  .getRect(
                    find.byElementPredicate((element) => element == text),
                  )
                  .bottom,
              lessThanOrEqualTo(bounds.bottom + .01),
            );
          }
          if (schedule) {
            expect(
              find.descendant(
                of: tile,
                matching: find.text('10-р сарын 5 · 20:00'),
              ),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byKey(const PageStorageKey('calendar-scroll')),
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final section in CalendarSection.values) {
    testWidgets('direct Calendar link selects ${section.name}', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: CalendarRoutes.location(section),
        catalog: catalogFromManga(MockMangaRepository.items),
      );
      expect(
        tester.widget<CalendarScreen>(find.byType(CalendarScreen)).section,
        section,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unknown Calendar query selects all', (tester) async {
    await pumpDollsApp(
      tester,
      initialLocation: '/calendar?section=unknown',
      catalog: catalogFromManga(MockMangaRepository.items),
    );
    expect(
      tester.widget<CalendarScreen>(find.byType(CalendarScreen)).section,
      CalendarSection.all,
    );
    final grid = tester.widget<SliverGrid>(
      find.byKey(const ValueKey('manhwa-grid')),
    );
    expect(grid.delegate.estimatedChildCount, 15);
  });

  testWidgets(
    'section URL, full group and scroll survive detail and reset on change',
    (tester) async {
      final catalog = catalogFromManga(MockMangaRepository.items);
      await pumpDollsApp(
        tester,
        initialLocation: CalendarRoutes.location(
          CalendarSection.latestChapters,
        ),
        catalog: catalog,
      );
      final scroll = tester
          .widget<CustomScrollView>(
            find.byKey(const PageStorageKey('calendar-scroll')),
          )
          .controller!;
      await tester.drag(
        find.byKey(const PageStorageKey('calendar-scroll')),
        const Offset(0, -450),
      );
      await tester.pumpAndSettle();
      final before = scroll.offset;
      expect(before, greaterThan(0));
      final selected = catalog.manga.firstWhere(
        (manga) => find
            .byKey(ValueKey('calendar-manga-${manga.id}'))
            .hitTestable()
            .evaluate()
            .isNotEmpty,
      );
      final tile = find.byKey(ValueKey('calendar-manga-${selected.id}'));
      final router = GoRouter.of(tester.element(find.byType(CalendarScreen)));
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MangaDetailScreen>(find.byType(MangaDetailScreen)).id,
        selected.id,
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(before, .1));
      expect(
        router.routeInformationProvider.value.uri.queryParameters['section'],
        'latestChapters',
      );
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Дууссан'));
      await tester.tap(find.text('Дууссан'));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.queryParameters['section'],
        'completed',
      );
      expect(scroll.offset, 0);
      router.go(CalendarRoutes.location(CalendarSection.recommended));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CalendarScreen>(find.byType(CalendarScreen)).section,
        CalendarSection.recommended,
      );
      expect(
        tester
            .widget<SliverGrid>(find.byKey(const ValueKey('manhwa-grid')))
            .delegate
            .estimatedChildCount,
        15,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('manhwa tile opens the detail module', (tester) async {
    await pumpDollsApp(
      tester,
      initialLocation: CalendarRoutes.calendar,
      catalog: catalogFromManga(MockMangaRepository.items),
    );
    await tester.tap(find.text('Гүнтний хүүхэд хэрэгтэй'));
    await tester.pumpAndSettle();
    final detail = tester.widget<MangaDetailScreen>(
      find.byType(MangaDetailScreen),
    );
    expect(detail.id, 'moonlit-heir');
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters the manhwa grid and weekly schedule', (tester) async {
    await pumpDollsApp(
      tester,
      initialLocation: CalendarRoutes.calendar,
      catalog: catalogFromManga(MockMangaRepository.items),
    );

    int itemCount() => tester
        .widget<SliverGrid>(find.byKey(const ValueKey('manhwa-grid')))
        .delegate
        .estimatedChildCount!;

    expect(find.byKey(const ValueKey('manhwa-grid')), findsOneWidget);
    expect(find.text('Бүгд'), findsOneWidget);
    expect(itemCount(), 15);

    await tester.tap(find.text('Хувиарь'));
    await tester.pump();
    expect(find.text('Даваа'), findsOneWidget);
    expect(find.text('Ням'), findsOneWidget);
    expect(find.text('Нөхрөө хэрхэн өөрийн талд оруулах вэ?'), findsOneWidget);
    expect(itemCount(), 1);

    await tester.tap(find.text('Бямба'));
    await tester.pump();
    expect(find.text('Гүнтний хүүхэд хэрэгтэй'), findsOneWidget);
    expect(find.text('Нөхрөө хэрхэн өөрийн талд оруулах вэ?'), findsNothing);

    for (final section in [
      ('Санал болгох', 15),
      ('Сүүлд орсон бүлэг', 15),
      ('Шинэ гаргалт', 4),
      ('Дууссан', 4),
      ('Бүгд', 15),
    ]) {
      final button = find.text(section.$1);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(itemCount(), section.$2);
    }
  });
}
