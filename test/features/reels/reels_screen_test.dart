import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/reels/application/short_video_feed.dart';
import 'package:dollsmanga_mobile_app/features/reels/data/short_videos_api.dart';
import 'package:dollsmanga_mobile_app/features/reels/presentation/reel_scene.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';
import '../../helpers/pump_dolls_app.dart';

const _series = '22222222-2222-4222-8222-222222222222';
String _id(int n) => '11111111-1111-4111-8111-${'$n'.padLeft(12, '0')}';

Map<String, Object?> _video(int n) => {
  'id': _id(n),
  'playbackUrl': 'https://cdn.example.com/$n.mp4',
  'hasLiked': false,
  'likeCount': 5,
  'series': {'id': _series, 'title': 'Манга'},
};

void main() {
  late ApiHarness h;
  late ShortVideoFeed feed;

  Future<void> settle(WidgetTester tester) async {
    // The fake HTTP stack runs on the test clock, so it completes only here.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    required void Function(ApiHarness h) routes,
    CatalogRepository catalog = const LocalCatalog(
      manga: [MangaDetailData(id: _series, title: 'Манга')],
    ),
    bool useFeed = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    h = ApiHarness();
    await drive(tester, h.start());
    // Before the first build: the screen asks for the feed as soon as it can.
    routes(h);
    feed = ShortVideoFeed(
      ShortVideosApi(
        client: h.reader,
        authenticated: h.writer,
        currentUserId: () => h.accountId,
      ),
    )..bindUser(h.accountId);
    final store = LocalState(InMemoryStorage());
    await drive(tester, store.restore());
    addTearDown(() {
      feed.dispose();
      store.dispose();
      h.dispose();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStateProvider.overrideWithValue(store),
          catalogProvider.overrideWithValue(catalog),
          if (useFeed) shortVideoFeedProvider.overrideWithValue(feed),
        ],
        child: const MaterialApp(home: ReelsScreen()),
      ),
    );
    await settle(tester);
  }

  void oneVideo(ApiHarness h) => h.on(
    'GET',
    'short-videos/feed',
    (_) => successReply({
      'videos': [_video(1)],
      'nextCursor': null,
    }),
  );

  Object ack(bool liked, int count) => {
    'videoId': _id(1),
    'hasLiked': liked,
    'likeCount': count,
  };

  testWidgets('shows the server videos and likes and unlikes through the API', (
    tester,
  ) async {
    await pump(
      tester,
      routes: (h) {
        oneVideo(h);
        h.on(
          'PUT',
          'short-videos/${_id(1)}/like',
          (_) => successReply(ack(true, 6)),
        );
        h.on(
          'DELETE',
          'short-videos/${_id(1)}/like',
          (_) => successReply(ack(false, 5)),
        );
      },
    );

    final heart = find.byKey(ValueKey('reel-like-${_id(1)}'));
    expect(heart, findsOneWidget);
    expect(find.byTooltip('Таалагдлаа'), findsOneWidget);

    await tester.tap(heart);
    await settle(tester);
    expect(find.byTooltip('Таалагдсаныг буцаах'), findsOneWidget);
    expect(h.calls('PUT', 'short-videos/${_id(1)}/like'), hasLength(1));

    await tester.tap(heart);
    await settle(tester);
    expect(find.byTooltip('Таалагдлаа'), findsOneWidget);
    expect(h.calls('DELETE', 'short-videos/${_id(1)}/like'), hasLength(1));
  });

  testWidgets('a refused like goes back and the reason is shown', (
    tester,
  ) async {
    await pump(
      tester,
      routes: (h) {
        oneVideo(h);
        h.on(
          'PUT',
          'short-videos/${_id(1)}/like',
          (_) => errorReply(429, 'Хэт олон хүсэлт'),
        );
      },
    );

    await tester.tap(find.byKey(ValueKey('reel-like-${_id(1)}')));
    await settle(tester);

    expect(find.text('Хэт олон хүсэлт'), findsOneWidget);
    expect(find.byTooltip('Таалагдлаа'), findsOneWidget);
  });

  testWidgets('a failed feed offers a retry that loads it', (tester) async {
    var fail = true;
    await pump(
      tester,
      routes: (h) => h.on(
        'GET',
        'short-videos/feed',
        (_) => fail
            ? errorReply(500, 'Серверийн алдаа')
            : successReply({
                'videos': [_video(1)],
                'nextCursor': null,
              }),
      ),
    );
    expect(find.text('Дахин оролдох'), findsOneWidget);
    expect(find.text('Серверийн алдаа'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Дахин оролдох'));
    await settle(tester);

    expect(find.byKey(ValueKey('reel-like-${_id(1)}')), findsOneWidget);
  });

  testWidgets('a switched-off feed shows the ordinary empty state', (
    tester,
  ) async {
    await pump(
      tester,
      routes: (h) => h.on(
        'GET',
        'short-videos/feed',
        (_) => errorReply(503, 'Идэвхгүй', code: 'SHORT_VIDEO_DISABLED'),
      ),
    );

    expect(find.byType(ReelsEmptyState), findsOneWidget);
    expect(find.text('Дахин оролдох'), findsNothing);
  });

  testWidgets('videos of a series the catalogue lacks are left out', (
    tester,
  ) async {
    await pump(tester, routes: oneVideo, catalog: const LocalCatalog());

    expect(find.byKey(ValueKey('reel-like-${_id(1)}')), findsNothing);
    expect(find.byType(ReelsEmptyState), findsOneWidget);
  });

  testWidgets('without a feed the screen keeps the catalogue reels', (
    tester,
  ) async {
    await pump(tester, routes: oneVideo, useFeed: false);

    expect(find.byType(ReelsEmptyState), findsOneWidget);
    expect(h.requests, isEmpty);
  });
}
