import 'package:dollsmanga_mobile_app/core/theme/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/manga_labels.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/catalog/widgets/catalog_results.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/widgets/manga_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _manga = Manga(
  id: 'search-layout-fixture',
  title: 'Сарны ордны өв залгамжлагчийн маш урт манганы гарчиг',
  subtitle: 'A long alternative manga title for a narrow results layout',
  coverPath: '',
  status: MangaStatus.ongoing,
  genres: {MangaGenre.fantasy, MangaGenre.romance, MangaGenre.adventure},
  chapterCount: 123,
  rating: 4.9,
);

Future<void> _pumpResults(
  WidgetTester tester, {
  required double width,
  required double scale,
  required Widget child,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

void main() {
  final normalColumns = <double, int>{280: 2, 360: 3, 390: 3, 768: 3, 1024: 4};
  final largeColumns = <double, int>{280: 1, 360: 2, 390: 2, 768: 2, 1024: 3};

  for (final entry in normalColumns.entries) {
    test('grid uses ${entry.value} columns at ${entry.key}px', () {
      expect(catalogGridColumns(entry.key, 1), entry.value);
      expect(catalogGridColumns(entry.key, 1.49), entry.value);
    });
  }

  for (final entry in largeColumns.entries) {
    test('2x grid uses ${entry.value} columns at ${entry.key}px', () {
      expect(catalogGridColumns(entry.key, 2), entry.value);
      expect(catalogGridColumns(entry.key, 1.5), entry.value);
    });

    testWidgets('2x grid tile fits its extent at ${entry.key}px', (
      tester,
    ) async {
      final columns = catalogGridColumns(entry.key, 2);
      final tileWidth = (entry.key - 32 - (columns - 1) * 14) / columns;
      final extent = catalogGridMainAxisExtent(tileWidth, 2);
      await _pumpResults(
        tester,
        width: entry.key,
        scale: 2,
        child: GridView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 12,
            mainAxisExtent: extent,
          ),
          children: [CatalogResultGridTile(manga: _manga, onTap: () {})],
        ),
      );

      final tile = find.byKey(
        const ValueKey('catalog-grid-search-layout-fixture'),
      );
      final cover = tester.getSize(find.byType(MangaCover));
      final tileRect = tester.getRect(tile);
      expect(cover.width / cover.height, closeTo(2 / 3, 0.001));
      expect(tileRect.height, closeTo(extent, 0.001));
      expect(
        tester.getBottomLeft(find.text(_manga.title)).dy,
        lessThanOrEqualTo(tileRect.bottom),
      );
      final title = tester.widget<Text>(find.text(_manga.title));
      expect(title.maxLines, 2);
      expect(title.style!.fontSize, 14);
      expect(title.style!.fontWeight, FontWeight.w600);
      expect(find.byType(Text), findsOneWidget);
      expect(find.text('Үргэлжилж буй'), findsNothing);
      expect(find.text(_manga.subtitle), findsNothing);
      expect(find.text('123 бүлэг'), findsNothing);
      expect(find.textContaining('★'), findsNothing);
      expect(extent, closeTo(tileWidth * 1.5 + 8 + 14 * 1.4 * 2 * 2, .001));
      expect(
        tester.widget<MangaCover>(find.byType(MangaCover)).borderRadius,
        12,
      );
      expect(
        tester.getTopLeft(find.text(_manga.title)).dy -
            tester.getBottomLeft(find.byType(MangaCover)).dy,
        closeTo(8, .001),
      );
      expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('list height grows with text while its cover stays 56x84', (
    tester,
  ) async {
    Future<void> pumpList(double scale) => _pumpResults(
      tester,
      width: 280,
      scale: scale,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: CatalogResultListTile(manga: _manga, onTap: () {}),
      ),
    );

    await pumpList(1);
    final tile = find.byKey(
      const ValueKey('catalog-list-search-layout-fixture'),
    );
    final regularHeight = tester.getSize(tile).height;
    expect(tester.getSize(find.byType(MangaCover)), const Size(56, 84));
    expect(find.text(_manga.subtitle), findsNothing);
    expect(find.text('Үргэлжилж буй'), findsNothing);
    expect(find.text('123 бүлэг'), findsNothing);
    expect(find.textContaining('★'), findsNothing);
    expect(regularHeight, 96);
    final textColumn = find.descendant(
      of: find.byType(CatalogResultListTile),
      matching: find.byType(Column),
    );
    expect(
      tester.getCenter(textColumn).dy,
      closeTo(tester.getCenter(find.byType(MangaCover)).dy, .001),
    );
    final material = tester.widget<Material>(
      find.ancestor(of: tile, matching: find.byType(Material)).first,
    );
    expect(material.color, Colors.transparent);
    expect(material.shape, isNull);
    expect(
      tester.getTopLeft(find.text(_manga.title)).dx -
          tester.getTopRight(find.byType(MangaCover)).dx,
      12,
    );
    expect(tester.takeException(), isNull);

    await pumpList(2);
    expect(tester.getSize(tile).height, greaterThan(regularHeight));
    expect(tester.getSize(find.byType(MangaCover)), const Size(56, 84));
    expect(
      tester.getCenter(textColumn).dy,
      closeTo(tester.getCenter(find.byType(MangaCover)).dy, .001),
    );
    expect(
      tester.getSize(tile).height,
      closeTo(tester.getSize(textColumn).height + 12, .001),
    );
    expect(
      find.text('Уран зөгнөлт · Хайр дурлал · Адал явдал'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.auto_stories_outlined), findsOneWidget);
    expect(find.text('123 бүлэг'), findsNothing);
    expect(find.textContaining('★'), findsNothing);
    expect(find.text(_manga.subtitle), findsNothing);
    expect(find.text('Үргэлжилж буй'), findsNothing);
    expect(find.byType(Text), findsNWidgets(2));
    final genres = find.text('Уран зөгнөлт · Хайр дурлал · Адал явдал');
    expect(tester.widget<Text>(genres).maxLines, 2);
    expect(
      tester.getTopLeft(genres).dy -
          tester.getBottomLeft(find.text(_manga.title)).dy,
      closeTo(4, .001),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('result tiles keep separate tap targets for the selected manga', (
    tester,
  ) async {
    var gridTaps = 0;
    var listTaps = 0;
    await _pumpResults(
      tester,
      width: 390,
      scale: 1,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            SizedBox(
              width: 160,
              height: catalogGridMainAxisExtent(160, 1),
              child: CatalogResultGridTile(
                manga: _manga,
                onTap: () => gridTaps++,
              ),
            ),
            CatalogResultListTile(manga: _manga, onTap: () => listTaps++),
          ],
        ),
      ),
    );

    await tester.tap(
      find.byKey(const ValueKey('catalog-grid-search-layout-fixture')),
    );
    expect(gridTaps, 1);
    expect(listTaps, 0);
    await tester.tap(
      find.byKey(const ValueKey('catalog-list-search-layout-fixture')),
    );
    expect(gridTaps, 1);
    expect(listTaps, 1);
    expect(tester.takeException(), isNull);
  });

  for (final status in MangaStatus.values) {
    for (final view in CatalogView.values) {
      testWidgets(
        '${view.name} hides ${status.name} status and alternative name',
        (tester) async {
          final manga = Manga(
            id: _manga.id,
            title: _manga.title,
            subtitle: _manga.subtitle,
            coverPath: '',
            status: status,
            genres: const {},
            chapterCount: 123,
            rating: 4.9,
          );
          await _pumpResults(
            tester,
            width: 280,
            scale: 2,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: view == CatalogView.grid
                  ? CatalogResultGridTile(manga: manga, onTap: () {})
                  : CatalogResultListTile(manga: manga, onTap: () {}),
            ),
          );

          expect(find.text(_manga.title), findsOneWidget);
          expect(find.text(_manga.subtitle), findsNothing);
          expect(find.text(status.label), findsNothing);
          expect(find.text('123 бүлэг'), findsNothing);
          expect(find.textContaining('★'), findsNothing);
          expect(find.byType(Text), findsOneWidget);
          if (view == CatalogView.list) {
            final column = find.descendant(
              of: find.byType(CatalogResultListTile),
              matching: find.byType(Column),
            );
            expect(tester.widget<Column>(column).children, hasLength(1));
            final tile = find.byKey(
              const ValueKey('catalog-list-search-layout-fixture'),
            );
            expect(tester.getSize(tile).height, 96);
            expect(
              tester.getCenter(column).dy,
              closeTo(tester.getCenter(find.byType(MangaCover)).dy, .001),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final view in CatalogView.values) {
    testWidgets('${view.name} skeleton fits a narrow 2x screen', (
      tester,
    ) async {
      await _pumpResults(
        tester,
        width: 280,
        scale: 2,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CatalogResultsSkeleton(view: view),
        ),
      );

      expect(find.byType(CatalogResultsSkeleton), findsOneWidget);
      expect(
        find.byType(GridView),
        view == CatalogView.grid ? findsOneWidget : findsNothing,
      );
      if (view == CatalogView.grid) {
        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate =
            grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, 1);
        expect(delegate.mainAxisSpacing, 20);
        expect(
          delegate.mainAxisExtent,
          closeTo(catalogGridMainAxisExtent(248, 2), .001),
        );
        final card = find
            .byKey(const ValueKey('catalog-grid-skeleton-card'))
            .first;
        expect(tester.widget<Column>(card).children, hasLength(3));
        expect(
          find.descendant(of: card, matching: find.byType(AspectRatio)),
          findsOneWidget,
        );
      } else {
        expect(
          find.byKey(const ValueKey('catalog-list-skeleton-card')),
          findsNWidgets(3),
        );
        final card = find
            .byKey(const ValueKey('catalog-list-skeleton-card'))
            .first;
        expect(
          tester.widget<Padding>(card).padding,
          const EdgeInsets.symmetric(vertical: 6),
        );
        final textColumn = find
            .descendant(of: card, matching: find.byType(Column))
            .first;
        expect(tester.widget<Column>(textColumn).children, hasLength(3));
        final row = tester.widget<Row>(
          find.descendant(of: card, matching: find.byType(Row)),
        );
        expect(row.crossAxisAlignment, CrossAxisAlignment.center);
        final coverRect = tester.getRect(
          find.descendant(
            of: card,
            matching: find.byWidget(row.children.first),
          ),
        );
        expect(coverRect.size, const Size(56, 84));
        expect(
          tester.getCenter(textColumn).dy,
          closeTo(coverRect.center.dy, .001),
        );
        final cards = find.byKey(const ValueKey('catalog-list-skeleton-card'));
        expect(
          tester.getTopLeft(cards.at(1)).dy -
              tester.getBottomLeft(cards.first).dy,
          closeTo(8, .001),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
