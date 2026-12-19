import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/catalog_loader.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/empty_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/home_page.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/catalog_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';
import '../../helpers/pump_dolls_app.dart';

void main() {
  testWidgets('a published layout updates an already open reader Home', (
    tester,
  ) async {
    final h = CatalogHarness(liveRefresh: true);
    addTearDown(h.dispose);
    final local = LocalState(InMemoryStorage());
    addTearDown(local.dispose);
    const first = CatalogHarness.seriesA;
    const second = CatalogHarness.seriesB;
    var published = false;
    final episode = CatalogHarness.episode();
    h.handler = (request) {
      final a = CatalogHarness.series(id: first, completed: published);
      final b = CatalogHarness.series(id: second, title: 'Featured second');
      Map<String, Object?> item(Map<String, dynamic> series, int position) => {
        'series': series,
        'position': position,
      };
      return switch (request.path) {
        'series' => authReply([a, b]),
        'episodes/latest' => authReply([episode]),
        'curation/home' => authReply({
          'sections': {
            'HERO': published ? [item(a, 1), item(b, 0)] : [item(a, 0)],
            'NEW_RELEASE': [item(b, 0)],
            'LATEST_CHAPTER': [
              item({...a, 'homeChapter': episode}, 0),
            ],
            'RECOMMENDED': [item(b, 0)],
            'COMPLETED': published ? [item(a, 0)] : [],
          },
          'display': {
            'hiddenSections': published ? ['RECOMMENDED'] : [],
            'manualLatest': published,
            'readerNotes': false,
            'announcement': published
                ? {'seriesId': second, 'text': 'New Home announcement'}
                : null,
          },
        }),
        _ => h.respond(request),
      };
    };
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(local),
          chatRepositoryProvider.overrideWithValue(const EmptyChatRepository()),
          catalogAutoRefreshProvider.overrideWithValue(true),
          catalogLoaderProvider.overrideWithValue(h.repo),
          catalogProvider.overrideWith((ref) {
            void update() => ref.invalidateSelf();
            h.repo.addListener(update);
            ref.onDispose(() => h.repo.removeListener(update));
            return h.repo.snapshot;
          }),
        ],
        child: const MaterialApp(home: CatalogHome()),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    HomeScreen screen() => tester.widget<HomeScreen>(find.byType(HomeScreen));
    Finder section(String title) => find.byWidgetPredicate(
      (w) => w is HomePosterSection && w.title == title,
    );
    // The featured pick leads; the rest of the library follows it.
    expect(screen().items.map((item) => item.id), [first, second]);
    expect(section('Санал болгох'), findsOneWidget);
    expect(section('Дууссан'), findsNothing);

    published = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(screen().items.map((item) => item.id), [second, first]);
    expect(section('Санал болгох'), findsNothing);
    expect(section('Дууссан'), findsOneWidget);
    expect(
      screen().feed.latestChapters.single.chapterId,
      CatalogHarness.episodeA,
    );
    expect(screen().feed.completed.single.statusName, 'Дууссан');
    expect(find.text('New Home announcement'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
