import 'dart:async';

import 'package:dollsmanga_mobile_app/core/theme/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/theme/app_colors.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/catalog/catalog_page.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/catalog/widgets/catalog_results.dart';
import 'package:dollsmanga_mobile_app/features/manga/presentation/catalog/widgets/manga_filter_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _items = [
  Manga(
    id: 'alpha',
    title: 'Манга нэг',
    subtitle: 'Moonlit Alpha',
    coverPath: '',
    status: MangaStatus.ongoing,
    genres: {MangaGenre.fantasy, MangaGenre.romance},
    chapterCount: 6,
    rating: 4.9,
  ),
  Manga(
    id: 'beta',
    title: 'Манга хоёр',
    subtitle: 'Moonlit Beta',
    coverPath: '',
    status: MangaStatus.ongoing,
    genres: {MangaGenre.fantasy},
    chapterCount: 7,
    rating: 4.8,
  ),
  Manga(
    id: 'gamma',
    title: 'Өөр нэр',
    subtitle: 'Moonlit Gamma',
    coverPath: '',
    status: MangaStatus.completed,
    genres: {MangaGenre.romance},
    chapterCount: 5,
    rating: 4.7,
  ),
];

class _Repository implements MangaRepository {
  _Repository([this.items = _items]);
  final List<Manga> items;

  @override
  Future<List<Manga>> fetchAll() async => items;
}

class _PendingRepository implements MangaRepository {
  final completer = Completer<List<Manga>>();

  @override
  Future<List<Manga>> fetchAll() => completer.future;
}

class _RetryRepository implements MangaRepository {
  int attempts = 0;

  @override
  Future<List<Manga>> fetchAll() async {
    if (++attempts == 1) throw StateError('offline');
    return _items;
  }
}

final _search = find.byKey(const ValueKey('catalog-search-field'));
final _results = find.byKey(const ValueKey('catalog-results-scroll'));
final _viewToggle = find.byKey(const ValueKey('catalog-view-toggle'));
const _shortQueryHint = 'Нэрээр хайхын тулд 2 тэмдэгт бичнэ үү';

Finder _genre(MangaGenre? genre) => find.byKey(
  ValueKey(genre == null ? 'catalog-genre-all' : 'catalog-genre-${genre.name}'),
);

Finder _genreSurface(MangaGenre? genre) =>
    find.byKey(ValueKey('catalog-genre-surface-${genre?.name ?? 'all'}'));

void _expectGenreBounds(WidgetTester tester, MangaGenre? genre) {
  final surface = _genreSurface(genre);
  expect(tester.getRect(_genre(genre)), tester.getRect(surface));
  final material = tester.widget<Material>(
    find.descendant(of: surface, matching: find.byType(Material)),
  );
  expect(material.type, MaterialType.transparency);
  expect(material.clipBehavior, Clip.antiAlias);
  expect(material.borderRadius, BorderRadius.circular(18));
  expect(
    tester.widget<InkWell>(_genre(genre)).borderRadius,
    material.borderRadius,
  );
  final chip = tester.widget<AnimatedContainer>(surface);
  expect(
    (chip.decoration! as BoxDecoration).borderRadius,
    material.borderRadius,
  );
  expect(
    (chip.foregroundDecoration! as BoxDecoration).borderRadius,
    material.borderRadius,
  );
}

Future<void> _pumpSearch(
  WidgetTester tester, {
  MangaRepository? repository,
  double scale = 1,
  bool reducedMotion = true,
  ValueChanged<String>? onSelected,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reducedMotion,
        ),
        child: child!,
      ),
      home: CatalogPage(
        repository: repository ?? _Repository(),
        onMangaSelected: onSelected,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _query(WidgetTester tester, String query) async {
  await tester.enterText(_search, query);
  await tester.pump();
}

Future<void> _selectGenre(WidgetTester tester, MangaGenre? genre) async {
  await tester.ensureVisible(_genre(genre));
  await tester.pumpAndSettle();
  await tester.tap(_genre(genre));
  await tester.pumpAndSettle();
}

void _expectHeaderLayout(WidgetTester tester, {required bool hasQuery}) {
  final bar = find.byKey(const ValueKey('catalog-search-bar'));
  final back = find.byKey(const ValueKey('catalog-search-back'));
  final clear = find.byKey(const ValueKey('catalog-search-clear'));
  final barRect = tester.getRect(bar);
  final fieldRect = tester.getRect(_search);
  final backRect = tester.getRect(back);
  expect(barRect.height, greaterThanOrEqualTo(52));
  expect(backRect.width, greaterThanOrEqualTo(44));
  expect(backRect.height, greaterThanOrEqualTo(44));
  expect(backRect.right, lessThanOrEqualTo(fieldRect.left));
  expect(fieldRect.width, greaterThan(0));
  expect(barRect.contains(backRect.center), isTrue);
  expect(barRect.contains(fieldRect.center), isTrue);
  final decoration = tester.widget<TextField>(_search).decoration!;
  expect(decoration.prefixIcon, isNull);
  expect(decoration.suffixIcon, isNull);
  expect(decoration.filled, isFalse);
  expect(decoration.enabledBorder, InputBorder.none);
  expect(decoration.focusedBorder, InputBorder.none);
  expect(find.byIcon(Icons.search_rounded), findsNothing);
  final surface =
      tester.widget<AnimatedContainer>(bar).decoration! as BoxDecoration;
  expect(surface.borderRadius, BorderRadius.circular(26));
  if (hasQuery) {
    final clearRect = tester.getRect(clear);
    expect(clearRect.width, greaterThanOrEqualTo(44));
    expect(clearRect.height, greaterThanOrEqualTo(44));
    expect(fieldRect.right, lessThanOrEqualTo(clearRect.left));
    expect(barRect.contains(clearRect.center), isTrue);
  } else {
    expect(clear, findsNothing);
  }
}

void main() {
  testWidgets('genre hits and pressed ink stay within the compact surface', (
    tester,
  ) async {
    await _pumpSearch(tester);
    final surface = _genreSurface(MangaGenre.fantasy);
    final bounds = tester.getRect(surface);
    _expectGenreBounds(tester, MangaGenre.fantasy);
    expect(bounds.height, inInclusiveRange(32, 36));
    await tester.tapAt(Offset(bounds.center.dx, bounds.top - 3));
    await tester.pump();
    expect(find.text('3 манга'), findsOneWidget);
    await tester.tapAt(Offset(bounds.right + 4, bounds.center.dy));
    await tester.pump();
    expect(find.text('3 манга'), findsOneWidget);

    final gesture = await tester.startGesture(bounds.center);
    await tester.pump(const Duration(milliseconds: 100));
    _expectGenreBounds(tester, MangaGenre.fantasy);
    expect(tester.getSize(surface), bounds.size);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('2 манга'), findsOneWidget);
    expect(tester.getSize(surface), bounds.size);
    await _selectGenre(tester, null);
    expect(find.text('3 манга'), findsOneWidget);
    expect(tester.getSize(surface), bounds.size);
  });

  testWidgets('search focus colors only the existing outer border', (
    tester,
  ) async {
    await _pumpSearch(tester);
    final bar = find.byKey(const ValueKey('catalog-search-bar'));
    BoxDecoration decoration() =>
        tester.widget<AnimatedContainer>(bar).decoration! as BoxDecoration;
    expect(
      (decoration().border! as Border).top.color,
      AppColors.text.withValues(alpha: .08),
    );
    await tester.tap(_search);
    await tester.pump();
    expect(
      (decoration().border! as Border).top.color,
      AppColors.gold.withValues(alpha: .42),
    );
    _expectHeaderLayout(tester, hasQuery: false);
    await _query(tester, 'moonlit');
    await tester.tap(find.byTooltip('Хайлтыг цэвэрлэх'));
    await tester.pump();
    expect(tester.widget<TextField>(_search).focusNode!.hasFocus, isTrue);
    expect(
      (decoration().border! as Border).top.color,
      AppColors.gold.withValues(alpha: .42),
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(
      (decoration().border! as Border).top.color,
      AppColors.text.withValues(alpha: .08),
    );
    _expectHeaderLayout(tester, hasQuery: false);
    expect(tester.takeException(), isNull);
  });

  for (final reducedMotion in [false, true]) {
    testWidgets('genre colors use ${reducedMotion ? 0 : 140}ms transitions', (
      tester,
    ) async {
      await _pumpSearch(tester, reducedMotion: reducedMotion);
      final surface = find.byKey(
        const ValueKey('catalog-genre-surface-fantasy'),
      );
      AnimatedContainer chip() => tester.widget<AnimatedContainer>(surface);
      expect(chip().duration, Duration(milliseconds: reducedMotion ? 0 : 140));
      expect(
        tester
            .widget<AnimatedContainer>(
              find.byKey(const ValueKey('catalog-search-bar')),
            )
            .duration,
        Duration(milliseconds: reducedMotion ? 0 : 140),
      );
      expect((chip().decoration! as BoxDecoration).color, Colors.transparent);
      await _selectGenre(tester, MangaGenre.fantasy);
      expect(
        (chip().decoration! as BoxDecoration).color,
        AppColors.gold.withValues(alpha: .12),
      );
      final textStyle = tester
          .widgetList<AnimatedDefaultTextStyle>(
            find.descendant(
              of: surface,
              matching: find.byType(AnimatedDefaultTextStyle),
            ),
          )
          .singleWhere((widget) => widget.style.color == AppColors.goldLight);
      expect(
        textStyle.duration,
        Duration(milliseconds: reducedMotion ? 0 : 140),
      );
      expect(textStyle.style.color, AppColors.goldLight);
    });
  }

  testWidgets('one view button toggles grid to list and back', (tester) async {
    await _pumpSearch(tester);
    expect(_viewToggle, findsOneWidget);
    expect(find.byType(CatalogResultGridTile), findsWidgets);
    expect(find.byTooltip('Жагсаалтаар харах'), findsOneWidget);
    expect(find.byIcon(Icons.view_agenda_outlined), findsOneWidget);
    expect(tester.getSize(_viewToggle).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(_viewToggle).height, greaterThanOrEqualTo(44));
    await tester.tap(_viewToggle);
    await tester.pump();
    expect(_viewToggle, findsOneWidget);
    expect(find.byType(CatalogResultGridTile), findsNothing);
    expect(find.byType(CatalogResultListTile), findsWidgets);
    final listTile = find.byKey(const ValueKey('catalog-list-alpha'));
    expect(tester.getSize(listTile).height, 96);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('catalog-list-beta'))).dy -
          tester.getBottomLeft(listTile).dy,
      closeTo(8, .001),
    );
    expect(
      find.descendant(of: listTile, matching: find.byType(Text)),
      findsNWidgets(2),
    );
    expect(find.text('Moonlit Alpha'), findsNothing);
    expect(find.text('Үргэлжилж буй'), findsNothing);
    expect(find.text('Дууссан'), findsNothing);
    expect(find.text('Уран зөгнөлт · Хайр дурлал'), findsOneWidget);
    expect(find.byTooltip('Торлон харах'), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    await tester.tap(_viewToggle);
    await tester.pump();
    expect(find.byType(CatalogResultGridTile), findsWidgets);
    expect(find.byType(CatalogResultListTile), findsNothing);
    expect(find.byTooltip('Жагсаалтаар харах'), findsOneWidget);
    expect(find.byIcon(Icons.view_agenda_outlined), findsOneWidget);
  });

  testWidgets('browse shows real catalog and inline genres without a sheet', (
    tester,
  ) async {
    await _pumpSearch(tester);
    expect(find.text('Манга сонирхох'), findsOneWidget);
    expect(find.text('3 манга'), findsOneWidget);
    expect(find.byType(CatalogResultGridTile), findsWidgets);
    expect(find.byType(MangaFilterPanel), findsNothing);
    expect(find.byTooltip('Шүүх'), findsNothing);
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('Мангаа хайж олоорой'), findsNothing);
    expect(
      find.byKey(const ValueKey('catalog-genre-selector')),
      findsOneWidget,
    );
    expect(_genre(null), findsOneWidget);
    _expectGenreBounds(tester, null);
    expect(tester.getSize(_genre(null)).height, inInclusiveRange(32, 36));
    for (final genre in MangaGenre.values) {
      expect(_genre(genre), findsOneWidget);
      _expectGenreBounds(tester, genre);
      final surface = find.byKey(
        ValueKey('catalog-genre-surface-${genre.name}'),
      );
      expect(tester.getSize(surface).height, inInclusiveRange(32, 36));
      final chip = tester.widget<AnimatedContainer>(surface);
      expect(
        (chip.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(18),
      );
      expect(chip.duration, Duration.zero);
    }
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<TextField>(_search).autofocus, isFalse);
    _expectHeaderLayout(tester, hasQuery: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only two trimmed Unicode graphemes filter manga names', (
    tester,
  ) async {
    await _pumpSearch(tester);
    for (final query in [' Ө ', 'a\u0301', '👨‍👩‍👧‍👦']) {
      await _query(tester, query);
      expect(find.text(_shortQueryHint), findsOneWidget);
      expect(find.text('3 манга'), findsOneWidget);
      expect(find.text('Манга сонирхох'), findsOneWidget);
    }
    await _query(tester, '  ');
    expect(find.text(_shortQueryHint), findsNothing);
    expect(find.text('3 манга'), findsOneWidget);
    await _query(tester, '  МА  ');
    expect(find.text('Хайлтын илэрц'), findsOneWidget);
    expect(find.text('2 манга'), findsOneWidget);
    await _query(tester, '  mOoNLit ');
    expect(find.text('3 манга'), findsOneWidget);
    await _query(tester, '👨‍👩‍👧‍👦a');
    expect(find.text('0 манга'), findsOneWidget);
    expect(find.text('Илэрц олдсонгүй'), findsOneWidget);
  });

  testWidgets('genres apply immediately and replace the previous selection', (
    tester,
  ) async {
    await _pumpSearch(tester);
    await _selectGenre(tester, MangaGenre.fantasy);
    expect(find.text('2 манга'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-alpha')), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-beta')), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-gamma')), findsNothing);
    await _selectGenre(tester, MangaGenre.romance);
    expect(find.text('2 манга'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-alpha')), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-gamma')), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-grid-beta')), findsNothing);
    await _selectGenre(tester, null);
    expect(find.text('3 манга'), findsOneWidget);
    expect(find.byType(MangaFilterPanel), findsNothing);
  });

  testWidgets('query and genre combine while clear preserves the genre', (
    tester,
  ) async {
    await _pumpSearch(tester);
    await _selectGenre(tester, MangaGenre.romance);
    await _query(tester, 'Манга');
    expect(find.text('1 манга'), findsOneWidget);
    _expectHeaderLayout(tester, hasQuery: true);
    await tester.tap(_viewToggle);
    await tester.pump();
    await tester.tap(find.byTooltip('Хайлтыг цэвэрлэх'));
    await tester.pump();
    expect(tester.widget<TextField>(_search).controller!.text, isEmpty);
    expect(find.text('2 манга'), findsOneWidget);
    expect(find.byKey(const ValueKey('catalog-list-beta')), findsNothing);
    expect(find.byType(CatalogResultListTile), findsWidgets);
    _expectHeaderLayout(tester, hasQuery: false);
    await _query(tester, ' М ');
    expect(find.text(_shortQueryHint), findsOneWidget);
    expect(find.text('2 манга'), findsOneWidget);
    await _selectGenre(tester, null);
    expect(tester.widget<TextField>(_search).controller!.text, ' М ');
    expect(find.text('3 манга'), findsOneWidget);
  });

  testWidgets('browse loading follows view and repository failure can retry', (
    tester,
  ) async {
    final pending = _PendingRepository();
    await _pumpSearch(tester, repository: pending);
    expect(find.byType(CatalogResultsSkeleton), findsOneWidget);
    await tester.tap(_viewToggle);
    await tester.pump();
    expect(
      tester
          .widget<CatalogResultsSkeleton>(find.byType(CatalogResultsSkeleton))
          .view,
      CatalogView.list,
    );
    pending.completer.complete(_items);
    await tester.pumpAndSettle();
    expect(find.byType(CatalogResultListTile), findsWidgets);
    expect(find.text('3 манга'), findsOneWidget);

    await _pumpSearch(tester, repository: _RetryRepository());
    expect(find.text('Ачаалж чадсангүй'), findsOneWidget);
    await _query(tester, 'moonlit');
    await _selectGenre(tester, MangaGenre.romance);
    await tester.tap(find.text('Дахин оролдох'));
    await tester.pumpAndSettle();
    expect(find.text('2 манга'), findsOneWidget);
    expect(tester.widget<TextField>(_search).controller!.text, 'moonlit');
  });

  testWidgets('empty repository is not presented as a query mismatch', (
    tester,
  ) async {
    await _pumpSearch(tester, repository: _Repository(const []));
    expect(find.text('0 манга'), findsOneWidget);
    expect(find.text('Каталог хоосон байна'), findsOneWidget);
    expect(find.text('Илэрц олдсонгүй'), findsNothing);
    expect(find.byType(CatalogResultGridTile), findsNothing);
    expect(find.text('Бүх төрлийг харах'), findsNothing);
  });

  testWidgets('zero results clear only genre without changing query', (
    tester,
  ) async {
    await _pumpSearch(tester);
    await _query(tester, 'Манга хоёр');
    await _selectGenre(tester, MangaGenre.romance);
    expect(find.text('Илэрц олдсонгүй'), findsOneWidget);
    expect(find.text('0 манга'), findsOneWidget);
    await tester.tap(find.text('Бүх төрлийг харах'));
    await tester.pump();
    expect(find.text('1 манга'), findsOneWidget);
    expect(tester.widget<TextField>(_search).controller!.text, 'Манга хоёр');
    await tester.tap(find.byTooltip('Хайлтыг цэвэрлэх'));
    await tester.pump();
    await _selectGenre(tester, MangaGenre.school);
    expect(find.text('0 манга'), findsOneWidget);
    expect(find.text('Бүх төрлийг харах'), findsOneWidget);
    await tester.tap(find.text('Бүх төрлийг харах'));
    await tester.pump();
    expect(find.text('3 манга'), findsOneWidget);
  });

  testWidgets('submit, result selection and drag dismiss the keyboard', (
    tester,
  ) async {
    String? selected;
    await _pumpSearch(tester, onSelected: (id) => selected = id);
    await _query(tester, 'Манга');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(_search);
    await tester.pump();
    await tester.drag(_results, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(_search);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('catalog-grid-alpha')));
    await tester.pump();
    expect(selected, 'alpha');
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('query, genre and view changes reset results scroll', (
    tester,
  ) async {
    final items = List.generate(
      20,
      (index) => Manga(
        id: 'item-$index',
        title: 'Манга $index',
        subtitle: 'Moonlit $index',
        coverPath: '',
        status: MangaStatus.ongoing,
        genres: const {MangaGenre.fantasy},
        chapterCount: 6,
        rating: 4.9,
      ),
    );
    await _pumpSearch(tester, repository: _Repository(items));
    final controller = tester.widget<CustomScrollView>(_results).controller!;
    final toggleView = tester.widget<IconButton>(_viewToggle).onPressed!;
    controller.jumpTo(300);
    await tester.pump();
    final headerTop = tester.getTopLeft(
      find.byKey(const ValueKey('catalog-search-bar')),
    );
    await _query(tester, 'М');
    expect(controller.offset, 0);
    controller.jumpTo(300);
    await tester.pump();
    await _query(tester, 'Манга');
    expect(controller.offset, 0);
    controller.jumpTo(300);
    await tester.pump();
    toggleView();
    await tester.pump();
    expect(controller.offset, 0);
    expect(find.byType(CatalogResultListTile), findsWidgets);
    controller.jumpTo(300);
    await tester.pump();
    await _selectGenre(tester, MangaGenre.fantasy);
    expect(controller.offset, 0);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('catalog-search-bar'))),
      headerTop,
    );
  });

  for (final width in [280.0, 360.0, 390.0, 768.0, 1024.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Search fits $width px at ${scale}x text with SafeArea/keyboard',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 20);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);
          await _pumpSearch(tester, scale: scale);
          expect(tester.takeException(), isNull);
          expect(tester.getTopLeft(_search).dy, greaterThanOrEqualTo(24));
          expect(tester.getSize(_search).height, greaterThanOrEqualTo(52));
          _expectHeaderLayout(tester, hasQuery: false);
          final bar = find.byKey(const ValueKey('catalog-search-bar'));
          expect(tester.getTopLeft(bar).dx, 16);
          final genreSelector = find.byKey(
            const ValueKey('catalog-genre-selector'),
          );
          expect(
            tester.getTopLeft(genreSelector).dy - tester.getBottomLeft(bar).dy,
            closeTo(10, .001),
          );
          final summary = find.byKey(const ValueKey('catalog-results-summary'));
          final summaryRect = tester.getRect(summary);
          expect(
            summaryRect.right,
            lessThanOrEqualTo(tester.getRect(_viewToggle).left),
          );
          final headingRect = tester.getRect(find.text('Манга сонирхох'));
          final countRect = tester.getRect(find.text('3 манга'));
          expect(headingRect.left, summaryRect.left);
          expect(headingRect.right, lessThanOrEqualTo(summaryRect.right));
          expect(countRect.right, lessThanOrEqualTo(summaryRect.right));
          if (width == 280 && scale == 2) {
            expect(countRect.top, greaterThanOrEqualTo(headingRect.bottom));
          }
          final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
          expect(
            (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
                .crossAxisCount,
            catalogGridColumns(width, scale),
          );
          if (scale == 2) expect(tester.getSize(bar).height, greaterThan(56));
          await _selectGenre(tester, MangaGenre.school);
          _expectGenreBounds(tester, MangaGenre.school);
          final genreSurface = find.byKey(
            const ValueKey('catalog-genre-surface-school'),
          );
          expect(
            tester.getSize(genreSurface).height,
            scale == 2 ? greaterThan(36) : inInclusiveRange(32, 36),
          );
          expect(tester.takeException(), isNull);
          await _selectGenre(tester, null);
          await _query(tester, 'moonlit');
          _expectHeaderLayout(tester, hasQuery: true);
          await tester.testTextInput.receiveAction(TextInputAction.search);
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.tap(_viewToggle);
          await tester.pump();
          expect(tester.takeException(), isNull);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          addTearDown(tester.view.resetViewInsets);
          await tester.tap(_search);
          await tester.pump();
          expect(tester.takeException(), isNull);
          await _selectGenre(tester, MangaGenre.romance);
          expect(find.text('2 манга'), findsOneWidget);
          expect(tester.takeException(), isNull);
          _expectHeaderLayout(tester, hasQuery: true);
        },
      );
    }
  }
}
