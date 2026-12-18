import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/features/rank/application/rank_providers.dart';
import 'package:dollsmanga_mobile_app/features/rank/presentation/manhwa_podium.dart';
import 'package:dollsmanga_mobile_app/features/rank/presentation/rank_widgets.dart';
import 'package:dollsmanga_mobile_app/features/rank/rank_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  Future<CatalogHarness> mount(WidgetTester tester, List<String> ranked) async {
    final h = CatalogHarness();
    addTearDown(h.dispose);
    const titles = {
      CatalogHarness.seriesA: 'Эхний манхва',
      CatalogHarness.seriesB: 'Хоёр дахь манхва',
    };
    h.handler = (request) {
      final rows = [
        for (final entry in titles.entries)
          CatalogHarness.series(id: entry.key, title: entry.value),
      ];
      return switch (request.path) {
        'series' => authReply(rows),
        'episodes/latest' => authReply([]),
        'curation/home' => authReply({
          'sections': {
            'MANHWA_RANK': [
              for (final (index, id) in ranked.indexed)
                {
                  'position': index,
                  'series': rows.firstWhere((row) => row['id'] == id),
                },
            ],
          },
          'display': {'hiddenSections': []},
        }),
        _ => h.respond(request),
      };
    };
    await tester.runAsync(h.repo.refresh);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rankShowsManhwaProvider.overrideWithValue(true),
          catalogLoaderProvider.overrideWithValue(h.repo),
          catalogProvider.overrideWith((ref) => h.repo.snapshot),
        ],
        child: const MaterialApp(home: RankScreen()),
      ),
    );
    await tester.pump();
    return h;
  }

  testWidgets('the Rank tab shows the manhwa Admin ranked, in order', (
    tester,
  ) async {
    await mount(tester, [CatalogHarness.seriesB, CatalogHarness.seriesA]);
    final podium = tester.widget<ManhwaPodium>(find.byType(ManhwaPodium));
    expect(podium.items.map((item) => item.title), [
      'Хоёр дахь манхва',
      'Эхний манхва',
    ]);
    expect(find.bySemanticsLabel('1-р байр, Хоёр дахь манхва'), findsOneWidget);
    expect(find.bySemanticsLabel('2-р байр, Эхний манхва'), findsOneWidget);
    // Readers are not ranked on this server.
    expect(find.byType(RankPodium), findsNothing);
    expect(find.byType(RankOwnCard), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without ranks the tab says none are chosen yet', (tester) async {
    await mount(tester, []);
    expect(find.byType(ManhwaPodium), findsNothing);
    expect(
      find.text('Шилдэг манхва одоогоор сонгогдоогүй байна.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
