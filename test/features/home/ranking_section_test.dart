import 'package:dollsmanga_mobile_app/features/home/data/mock_ranking.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/edge_compressing_carousel.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/ranking_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ranking shows the first five weekly entries', (tester) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RankingSection())),
      ),
    );

    expect(find.text('Долоо хоногийн шилдэг 5 манга'), findsOneWidget);
    expect(
      find.text('Яагаад хэн ч миний талд байдаггүй юм бэ?'),
      findsOneWidget,
    );
    expect(find.text('Нөхрөө хэрхэн өөрийн талд оруулах вэ?'), findsOneWidget);
    expect(find.text('Баяртай, Эрхи'), findsNothing);
    expect(MockRanking.week.take(5).map((entry) => entry.coverPath), const [
      'assets/images/weekly_top/manga7.webp',
      'assets/images/weekly_top/manga5.webp',
      'assets/images/weekly_top/manga4.webp',
      'assets/images/weekly_top/manga3.webp',
      'assets/images/weekly_top/manga2.webp',
    ]);
    expect(find.byType(EdgeCompressingCarousel), findsOneWidget);
    expect(
      tester
          .widget<EdgeCompressingCarousel>(find.byType(EdgeCompressingCarousel))
          .itemSpacing,
      16,
    );
    expect(
      tester
          .widget<EdgeCompressingCarousel>(find.byType(EdgeCompressingCarousel))
          .borderRadius,
      BorderRadius.circular(12),
    );
    expect(
      tester
          .widget<EdgeCompressingCarousel>(find.byType(EdgeCompressingCarousel))
          .maxCoverScale,
      1.025,
    );
    expect(
      tester
          .widget<EdgeCompressingCarousel>(find.byType(EdgeCompressingCarousel))
          .foregroundBuilder,
      isNull,
    );
    for (var rank = 1; rank <= 5; rank++) {
      expect(find.byKey(ValueKey('weekly-rank-number-$rank')), findsOneWidget);
      expect(find.text('$rank'), findsOneWidget);
    }
    final rank = tester.widget<Text>(find.text('1'));
    expect(rank.style?.foreground, isNull);
    expect(rank.style?.color, Colors.white);
    expect(rank.style?.shadows, const [
      Shadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2)),
    ]);
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('ranking ignores non-week periods in the Figma strip', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: RankingSection())),
      ),
    );

    expect(find.text('Сар'), findsNothing);
    expect(find.text('Бүгд'), findsNothing);
    expect(find.text('Хөх лууны тангараг'), findsNothing);
  });

  testWidgets('tapping an entry reports its catalog id', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RankingSection(onSelected: (id) => selected = id),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Яагаад хэн ч миний талд байдаггүй юм бэ?'));
    expect(selected, 'why-is-no-one-on-my-side');
  });

  test('edge crop follows the viewport bounds without distorting cards', () {
    const itemWidth = 135.0;
    const itemHeight = 200.0;
    const viewportWidth = 390.0;

    expect(
      edgeCropRect(
        itemLeft: 120,
        viewportWidth: viewportWidth,
        itemWidth: itemWidth,
        itemHeight: itemHeight,
      ),
      const Rect.fromLTWH(0, 0, itemWidth, itemHeight),
    );
    final leftCrop = edgeCropRect(
      itemLeft: -35,
      viewportWidth: viewportWidth,
      itemWidth: itemWidth,
      itemHeight: itemHeight,
    );
    expect(leftCrop, const Rect.fromLTWH(35, 0, 100, itemHeight));

    final rightCrop = edgeCropRect(
      itemLeft: 310,
      viewportWidth: viewportWidth,
      itemWidth: itemWidth,
      itemHeight: itemHeight,
    );
    expect(rightCrop, const Rect.fromLTWH(0, 0, 80, itemHeight));

    expect(
      edgeCropRect(
        itemLeft: -itemWidth,
        viewportWidth: viewportWidth,
        itemWidth: itemWidth,
        itemHeight: itemHeight,
      ),
      const Rect.fromLTWH(itemWidth, 0, 0, itemHeight),
    );
  });

  test('cover zoom is symmetric and peaks at the viewport center', () {
    expect(
      edgeCoverScale(itemCenter: 195, viewportWidth: 390, itemWidth: 135),
      closeTo(1.025, .0001),
    );
    expect(
      edgeCoverScale(itemCenter: 67.5, viewportWidth: 390, itemWidth: 135),
      1,
    );
    final left = edgeCoverScale(
      itemCenter: 130,
      viewportWidth: 390,
      itemWidth: 135,
    );
    final right = edgeCoverScale(
      itemCenter: 260,
      viewportWidth: 390,
      itemWidth: 135,
    );
    expect(left, greaterThan(1));
    expect(left, lessThan(1.025));
    expect(left, closeTo(right, .0001));
  });

  testWidgets('rank stays attached to its own card while scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: RankingSection())),
    );
    final rank = find.byKey(const ValueKey('weekly-rank-number-2'));
    final card = find.ancestor(of: rank, matching: find.byType(InkWell)).first;
    double relativeRankLeft() =>
        (tester.getTopLeft(rank).dx - tester.getTopLeft(card).dx) /
        tester.getSize(card).width;
    final before = relativeRankLeft();
    final row = find.descendant(
      of: find.byType(RankingSection),
      matching: find.byType(ListView),
    );
    await tester.drag(row, const Offset(-80, 0));
    await tester.pumpAndSettle();
    final list = tester.widget<ListView>(row);
    expect(list.controller!.offset, greaterThan(0));
    expect(relativeRankLeft(), closeTo(before, .001));
    expect(
      tester.widget<Text>(find.text('2')).textScaler,
      TextScaler.noScaling,
    );
    expect(tester.takeException(), isNull);
  });

  test('edge title fades as the card is cropped', () {
    expect(edgeTitleOpacity(visibleFraction: 1), 1);
    expect(edgeTitleOpacity(visibleFraction: .78), 0);
    final fading = edgeTitleOpacity(visibleFraction: .89);
    expect(fading, greaterThan(0));
    expect(fading, lessThan(1));
    expect(edgeTitleOpacity(visibleFraction: .9, reduceMotion: true), 0);
    expect(edgeTitleOpacity(visibleFraction: 1, reduceMotion: true), 1);
  });
}
