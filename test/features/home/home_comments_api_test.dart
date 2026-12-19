import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/features/home/application/home_comments_controller.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_home_comments_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/reader_notes_section.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_page.dart';
import 'package:dollsmanga_mobile_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/home_comments_fixture.dart';
import '../../helpers/pump_dolls_app.dart';

const _catalog = LocalCatalog(
  manga: [
    MangaDetailData(
      id: ApiHarness.seriesA,
      title: 'Каталогийн манга',
      chapters: [ChapterSummary(id: ApiHarness.episodeA, number: 1)],
    ),
  ],
  home: HomeFeedData(
    latestChapters: [
      MangaPreview(id: ApiHarness.seriesA, title: 'Каталогийн манга'),
    ],
  ),
);

void main() {
  late ApiHarness server;
  setUp(() => server = ApiHarness(signedIn: false));
  tearDown(() => server.dispose());

  void page(List<Map<String, dynamic>> rows, {String? next}) {
    server.on(
      'GET',
      'comments/home',
      (_) => successReply({'comments': rows, 'nextCursor': next}),
    );
  }

  Future<void> open(WidgetTester tester, {bool settle = true}) async {
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await pumpDollsApp(
      tester,
      catalog: _catalog,
      settle: settle,
      extraOverrides: [
        homeCommentsRepositoryProvider.overrideWithValue(
          ApiHomeCommentsRepository(server.public),
        ),
      ],
    );
  }

  /// Home opens on the cinema, so targets can start below the fold.
  Future<void> tapCentered(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
    await tester.pump();
    await tester.tap(finder);
  }

  List<ReaderNote> notes(WidgetTester tester) =>
      tester.widget<ReaderNotesSection>(find.byType(ReaderNotesSection)).notes;

  testWidgets(
    'selected notes use their own title and images, even outside the catalog',
    (tester) async {
      final row = homeCommentJson(seriesId: 'unlisted-series');
      (row['user'] as Map)['avatar'] = 'https://img.test/profile.webp';
      (row['series'] as Map)['posterImage'] = 'https://img.test/poster.webp';
      page([row]);
      await open(tester);
      expect(find.text('Сонгосон сэтгэгдэл'), findsOneWidget);
      expect(notes(tester).single.mangaId, 'unlisted-series');
      expect(notes(tester).single.mangaTitle, 'Сонгосон манга');
      final avatar = find.descendant(
        of: find.byKey(const ValueKey('reader-note-avatar-$homeCommentA')),
        matching: find.byType(Image),
      );
      expect(
        tester.widget<Image>(avatar).image,
        const NetworkImage('https://img.test/profile.webp'),
      );
      expect(
        notes(tester).single.mangaCoverAssetPath,
        'https://img.test/poster.webp',
      );
      expect(notes(tester).single.timeLabel, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an empty server selection shows the four fixed Home comments', (
    tester,
  ) async {
    page([]);
    await open(tester);
    expect(server.requests, hasLength(1));
    expect(notes(tester).map((note) => note.displayName), [
      'Саруул',
      'Номин',
      'Ану',
      'Мишээл',
    ]);
    // They sit on the library's own titles, so the cards show real covers.
    expect(notes(tester).map((note) => note.mangaId).toSet(), {
      ApiHarness.seriesA,
    });
    expect(find.byKey(const ValueKey('home-comments-more')), findsNothing);
    expect(find.byKey(const ValueKey('home-comments-retry')), findsNothing);
    expect(find.text('Сүүлд орсон бүлэг'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('home-poster-Сүүлд орсон бүлэг-${ApiHarness.seriesA}'),
      ),
      findsOneWidget,
    );
    // A fixed comment has no thread; it opens its title.
    await tapCentered(tester, find.textContaining('Зураглал нь үнэхээр гоё'));
    await tester.pumpAndSettle();
    final detail = tester.widget<MangaDetailScreen>(
      find.byType(MangaDetailScreen),
    );
    expect(detail.id, ApiHarness.seriesA);
    expect(detail.openComments, isFalse);
  });

  testWidgets(
    'comment loading does not replace loaded catalog cards with skeletons',
    (tester) async {
      final reply = Completer<ResponseBody>();
      server.on('GET', 'comments/home', (_) => reply.future);
      await open(tester, settle: false);
      expect(
        tester
            .widget<ReaderNotesSection>(find.byType(ReaderNotesSection))
            .placeholder,
        isTrue,
      );
      final latest = find.byWidgetPredicate(
        (w) => w is HomePosterSection && w.title == 'Сүүлд орсон бүлэг',
      );
      expect(tester.widget<HomePosterSection>(latest).placeholder, isFalse);
      expect(
        find.byKey(
          const ValueKey('home-poster-Сүүлд орсон бүлэг-${ApiHarness.seriesA}'),
        ),
        findsOneWidget,
      );
      reply.complete(successReply({'comments': [], 'nextCursor': null}));
      await tester.pumpAndSettle();
      expect(notes(tester), hasLength(4));
      expect(
        tester
            .widget<ReaderNotesSection>(find.byType(ReaderNotesSection))
            .placeholder,
        isFalse,
      );
    },
  );

  testWidgets('a comment 429 keeps Home usable and can be retried', (
    tester,
  ) async {
    server.on(
      'GET',
      'comments/home',
      (_) => errorReply(429, 'Түр хүлээнэ үү.'),
    );
    await open(tester);
    expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('home-poster-Сүүлд орсон бүлэг-${ApiHarness.seriesA}'),
      ),
      findsOneWidget,
    );
    expect(server.requests, hasLength(1));
    page([homeCommentJson()]);
    await tapCentered(
      tester,
      find.byKey(const ValueKey('home-comments-retry')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Түр хүлээнэ үү.'), findsNothing);
    expect(notes(tester).single.id, homeCommentA);
    expect(server.requests, hasLength(2));
  });

  testWidgets('load more appends once and disappears at the end', (
    tester,
  ) async {
    page([homeCommentJson()], next: homeCommentA);
    await open(tester);
    final reply = Completer<ResponseBody>();
    server.on('GET', 'comments/home', (_) => reply.future);
    final button = find.byKey(const ValueKey('home-comments-more'));
    await tapCentered(tester, button);
    await tester.pump();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.text('Ачаалж байна…'), findsOneWidget);
    reply.complete(
      successReply({
        'comments': [homeCommentJson(id: homeCommentB)],
        'nextCursor': null,
      }),
    );
    await tester.pumpAndSettle();
    expect(notes(tester).map((note) => note.id), [homeCommentA, homeCommentB]);
    expect(button, findsNothing);
    expect(server.requests, hasLength(2));
    expect(server.requests.last.queryParameters['cursor'], homeCommentA);
  });

  testWidgets('a failed next page keeps notes and retries that same cursor', (
    tester,
  ) async {
    page([homeCommentJson()], next: homeCommentA);
    await open(tester);
    server.on(
      'GET',
      'comments/home',
      (_) => errorReply(429, 'Түр хүлээнэ үү.'),
    );
    final more = find.byKey(const ValueKey('home-comments-more'));
    await tapCentered(tester, more);
    await tester.pumpAndSettle();
    expect(notes(tester).single.id, homeCommentA);
    expect(find.text('Түр хүлээнэ үү.'), findsOneWidget);
    page([homeCommentJson(id: homeCommentB)]);
    final retry = find.byKey(const ValueKey('home-comments-retry'));
    await tapCentered(tester, retry);
    await tester.pumpAndSettle();
    expect(notes(tester).map((note) => note.id), [homeCommentA, homeCommentB]);
    expect(server.requests.last.queryParameters['cursor'], homeCommentA);
  });

  testWidgets('a missing cursor comment retries from page one', (tester) async {
    page([homeCommentJson()], next: homeCommentA);
    await open(tester);
    server.on(
      'GET',
      'comments/home',
      (_) => errorReply(400, 'Cursor comment олдсонгүй'),
    );
    final more = find.byKey(const ValueKey('home-comments-more'));
    await tapCentered(tester, more);
    await tester.pumpAndSettle();
    expect(find.text('Cursor comment олдсонгүй'), findsOneWidget);
    page([homeCommentJson(id: homeCommentB)]);
    final retry = find.byKey(const ValueKey('home-comments-retry'));
    await tapCentered(tester, retry);
    await tester.pumpAndSettle();
    expect(server.requests.last.queryParameters.containsKey('cursor'), isFalse);
    expect(notes(tester).single.id, homeCommentB);
  });

  testWidgets('pull to refresh starts a fresh selection without a cursor', (
    tester,
  ) async {
    page([homeCommentJson()], next: homeCommentA);
    await open(tester);
    page([homeCommentJson(id: homeCommentB)]);
    await tester.fling(
      find.byKey(const PageStorageKey('home-scroll')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(server.requests, hasLength(2));
    expect(server.requests.last.queryParameters.containsKey('cursor'), isFalse);
    expect(notes(tester).single.id, homeCommentB);
  });

  testWidgets('a series note opens that series comments', (tester) async {
    page([homeCommentJson()]);
    await open(tester);
    await tapCentered(tester, find.text('Сонгосон сэтгэгдэл'));
    await tester.pumpAndSettle();
    final detail = tester.widget<MangaDetailScreen>(
      find.byType(MangaDetailScreen),
    );
    expect(detail.id, ApiHarness.seriesA);
    expect(detail.openComments, isTrue);
  });

  testWidgets(
    'an episode note opens the exact chapter rather than the series thread',
    (tester) async {
      page([homeCommentJson(episode: true)]);
      await open(tester);
      await tapCentered(tester, find.text('Сонгосон сэтгэгдэл'));
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderScreen>(find.byType(ReaderScreen));
      expect(reader.mangaId, ApiHarness.seriesA);
      expect(reader.chapterId, ApiHarness.episodeA);
    },
  );

  testWidgets('the public author id does not open an invented profile', (
    tester,
  ) async {
    page([homeCommentJson()]);
    await open(tester);
    await tapCentered(
      tester,
      find.byKey(const ValueKey('reader-note-avatar-$homeCommentA')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsNothing);
    expect(
      find.text('Хэрэглэгчийн мэдээлэл хараахан холбогдоогүй байна.'),
      findsOneWidget,
    );
    expect(server.requests, hasLength(1));
  });

  for (final width in [360.0, 1024.0]) {
    testWidgets('notes and errors fit at $width with 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final row = homeCommentJson(
        content: List.filled(25, 'Урт сэтгэгдэл 👋').join(' '),
      );
      (row['user'] as Map)['name'] = List.filled(20, 'Уншигч').join(' ');
      page([row], next: homeCommentA);
      await open(tester);
      expect(tester.takeException(), isNull);
      server.on(
        'GET',
        'comments/home',
        (_) => errorReply(429, List.filled(20, 'Түр хүлээнэ үү.').join(' ')),
      );
      final more = find.byKey(const ValueKey('home-comments-more'));
      await tapCentered(tester, more);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-comments-retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without the live adapter no home comments request is made', (
    tester,
  ) async {
    await pumpDollsApp(tester, catalog: _catalog);
    expect(server.requests, isEmpty);
    expect(find.byType(ReaderNotesSection), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
