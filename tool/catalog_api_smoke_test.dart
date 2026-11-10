// Explicit read-only staging check. This never changes likes or signs in.
// flutter test --no-pub tool/catalog_api_smoke_test.dart
import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/app/app_config.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/core/network/api_failure.dart';
import 'package:dollsmanga_mobile_app/features/calendar/data/api_schedule_repository.dart';
import 'package:dollsmanga_mobile_app/features/calendar/domain/schedule_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/data/api_trending_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/api_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/catalog_options.dart';
import 'package:dollsmanga_mobile_app/features/rank/data/api_rank_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('latest episodes parse live and keep Reader identities', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    final repo = ApiMangaRepository(
      client: client,
      publicClient: client,
      authenticatedClient: client,
    );
    addTearDown(repo.dispose);
    final response = await client.get<Object?>('episodes/latest');
    expect(response.statusCode, 200);
    expect(response.data, isA<List>());
    final rows = (response.data as List).cast<Map<String, dynamic>>();
    expect(rows.length, lessThanOrEqualTo(30));
    final identities = <String, String>{};
    DateTime? previous;
    for (final row in rows) {
      final series = row['series'] as Map<String, dynamic>;
      expect(row['seriesId'], series['id']);
      expect(row['status'], 'PUBLISHED');
      expect(row['isDeleted'], isNot(true));
      identities[row['id'] as String] = series['id'] as String;
      final published = DateTime.parse(row['publishedAt'] as String);
      if (previous != null) expect(published.isAfter(previous), isFalse);
      previous = published;
    }
    await repo.refresh();
    expect(repo.homeError, isNull);
    expect(repo.snapshot.home.state, FeedState.ready);
    final chapters = repo.snapshot.home.latestChapters
        .where((item) => item.chapterId != null)
        .toList();
    expect(
      chapters.map((item) => item.chapterId),
      unorderedEquals(identities.keys),
    );
    for (final item in chapters) {
      expect(item.id, identities[item.chapterId]);
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('series detail and separate chapters parse live', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    final repo = ApiMangaRepository(
      client: client,
      publicClient: client,
      authenticatedClient: client,
    );
    addTearDown(repo.dispose);
    for (final row in (await repo.fetchAll()).take(3)) {
      final detail = await repo.fetchDetail(row.id);
      expect(detail.id, row.id);
      expect(detail.title, isNotEmpty);
      expect(repo.cachedDetail(row.id), isNotNull);
      expect(
        detail.chapters.map((c) => c.id).toSet(),
        hasLength(detail.chapters.length),
      );
      expect(detail.chapters.every((c) => c.pages.isEmpty), isTrue);
    }
    await expectLater(
      repo.fetchDetail('00000000-0000-4000-8000-000000000000'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('series list and combined search filters parse live', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    final repo = ApiMangaRepository(
      client: client,
      publicClient: client,
      authenticatedClient: client,
    );
    addTearDown(repo.dispose);
    final all = await repo.fetchAll();
    if (all.isEmpty) return;
    final sample = all.first;
    final genre = sample.catalogGenres.firstOrNull?.slug;
    final status = sample.serverStatus?.id;
    final filtered = await repo.search(
      q: '  ${sample.title}  ',
      genre: genre,
      status: status,
    );
    expect(filtered.map((item) => item.id), contains(sample.id));
    for (final item in filtered) {
      if (genre != null) {
        expect(item.catalogGenres.map((g) => g.slug), contains(genre));
      }
      if (status != null) expect(item.serverStatus?.id, status);
      expect(repo.snapshot.find(item.id), isNotNull);
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('home curation parses live and retains catalog metadata', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    final repo = ApiMangaRepository(
      client: client,
      publicClient: client,
      authenticatedClient: client,
    );
    addTearDown(repo.dispose);
    final response = await client.get<Object?>('curation/home');
    expect(response.statusCode, 200);
    expect(response.data, isA<Map<String, dynamic>>());
    final body = response.data as Map<String, dynamic>;
    expect(body.containsKey('data'), isFalse);
    expect(body['sections'], isA<Map<String, dynamic>>());
    final sections = body['sections'] as Map<String, dynamic>;
    for (final key in ['HERO', 'LATEST_CHAPTER', 'RECOMMENDED', 'COMPLETED']) {
      expect(sections[key], isA<List>(), reason: key);
    }
    await repo.refresh();
    expect(repo.homeError, isNull);
    expect(repo.snapshot.home.state, FeedState.ready);
    final snapshot = repo.snapshot;
    for (final id in [
      ...snapshot.featuredIds,
      ...snapshot.home.newReleases.map((item) => item.id),
      ...snapshot.home.latestChapters.map((item) => item.id),
      ...snapshot.home.recommendations.map((item) => item.id),
      ...snapshot.home.completed.map((item) => item.id),
    ]) {
      expect(snapshot.find(id), isNotNull, reason: id);
    }
    final listed = (await client.get<List<dynamic>>('series')).data!;
    for (final row in listed.cast<Map<String, dynamic>>()) {
      final series = snapshot.find(row['id'] as String)!;
      expect(series.chatEnabled, row['chatEnabled'] != false);
      final translator = row['translator'];
      expect(
        series.translator,
        translator is String && translator.trim().isNotEmpty
            ? translator
            : null,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('public catalog, genres, pagination, ranking and Reader contracts parse live', () async {
    final authClient = createApiDio(AppConfig.apiBaseUrl);
    final publicClient = createApiDio(AppConfig.apiBaseUrl);
    final repo = ApiMangaRepository(
      client: createApiDio(AppConfig.apiBaseUrl),
      publicClient: publicClient,
      authenticatedClient: authClient,
    );
    addTearDown(repo.dispose);
    addTearDown(() => authClient.close(force: true));
    await repo.refresh();
    expect(repo.homeError, isNull);
    expect(repo.snapshot.home.state, FeedState.ready);
    expect(await repo.fetchStatuses(), isNotEmpty);
    final genres = await repo.fetchGenres();
    await repo.fetchGenres(sort: GenreSort.name);
    await repo.fetchLegacyGenres();
    if (genres.isNotEmpty) {
      final page = await repo.fetchGenrePage(genres.first.slug, limit: 1);
      expect(page.genre.slug, genres.first.slug);
      expect(page.page, 1);
      expect(page.limit, 1);
    }
    await ApiRankRepository(publicClient).fetchUsers(limit: 2);
    final all = await repo.fetchAll();
    expect(
      await repo.search(q: '__codex_catalog_no_match_20261024__'),
      isEmpty,
    );
    for (final series in all) {
      final detail = await repo.fetchDetail(series.id);
      expect(detail.id, series.id);
      if (detail.chapters.isEmpty) continue;
      final chapter = detail.chapters.first;
      final reader = await repo.fetchEpisode(detail.id, chapter.id);
      expect(reader.chapters.any((c) => c.id == chapter.id), isTrue);
      final numeric = await repo.fetchEpisodeByNumber(
        detail.id,
        chapter.number,
      );
      expect(
        numeric.chapters.any(
          (c) => c.id == chapter.id && c.number == chapter.number,
        ),
        isTrue,
      );
      break;
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'public series statuses parse live and every ID is a usable filter',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      final repo = ApiMangaRepository(
        client: client,
        publicClient: client,
        authenticatedClient: client,
      );
      addTearDown(repo.dispose);
      addTearDown(() => client.close(force: true));
      final response = await client.get<Object?>('series-statuses');
      expect(response.statusCode, 200);
      expect(response.data, isA<List>());
      for (final row in (response.data as List).cast<Map<String, dynamic>>()) {
        expect(row['id'], isA<String>());
        expect(row['name'], isA<String>());
        expect(row['color'], matches(RegExp(r'^#[0-9a-fA-F]{6}$')));
        expect(row['sortOrder'], isA<int>());
        expect(row['isDefault'], isA<bool>());
        expect(row['isCompleted'], isA<bool>());
      }
      final statuses = await repo.fetchStatuses();
      expect(statuses, hasLength((response.data as List).length));
      expect(statuses.map((s) => s.id).toSet(), hasLength(statuses.length));
      final order = statuses.map((s) => s.sortOrder).toList();
      expect(order, [...order]..sort());
      final ids = statuses.map((s) => s.id).toSet();
      for (final series in await repo.fetchAll()) {
        expect(ids, contains(series.serverStatus?.id), reason: series.id);
      }
      for (final status in statuses) {
        for (final item in await repo.search(status: status.id)) {
          expect(item.serverStatus?.id, status.id);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'public genres parse live and each count matches what its slug lists',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      final repo = ApiMangaRepository(
        client: client,
        publicClient: client,
        authenticatedClient: client,
      );
      addTearDown(repo.dispose);
      addTearDown(() => client.close(force: true));
      final response = await client.get<Object?>('genres');
      expect(response.statusCode, 200);
      expect(response.data, isA<List>());
      for (final row in (response.data as List).cast<Map<String, dynamic>>()) {
        expect(row['id'], isA<String>());
        expect(row['name'], isA<String>());
        expect(row['slug'], isA<String>());
        expect(row['count'], isA<int>());
      }
      final byCount = await repo.fetchGenres();
      final byName = await repo.fetchGenres(sort: GenreSort.name);
      expect(byCount, hasLength((response.data as List).length));
      expect(byCount.map((g) => g.slug).toSet(), hasLength(byCount.length));
      expect(
        byName.map((g) => g.slug).toSet(),
        byCount.map((g) => g.slug).toSet(),
      );
      final counts = byCount.map((g) => g.count).toList();
      expect(counts, [...counts]..sort((a, b) => b.compareTo(a)));
      final legacy = {
        for (final g in await repo.fetchLegacyGenres()) g.id: g.count,
      };
      for (final genre in byCount) {
        expect(legacy[genre.id], genre.count, reason: genre.slug);
        expect((await repo.search(genre: genre.slug)).length, genre.count);
        final page = await repo.fetchGenrePage(genre.slug, limit: 1);
        expect(page.total, genre.count);
      }
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'public genre pages walk live without overlap and 404 an unknown slug',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      final repo = ApiMangaRepository(
        client: client,
        publicClient: client,
        authenticatedClient: client,
      );
      addTearDown(repo.dispose);
      addTearDown(() => client.close(force: true));
      for (final genre in await repo.fetchGenres()) {
        final seen = <String>[];
        var pages = 1;
        // Capped so a large catalogue cannot burn the 500 per 15 min limit.
        for (var page = 1; page <= pages && page <= 5; page++) {
          final result = await repo.fetchGenrePage(
            genre.slug,
            page: page,
            limit: 2,
          );
          pages = result.totalPages;
          seen.addAll(result.items.map((m) => m.id));
        }
        expect(seen.toSet(), hasLength(seen.length), reason: genre.slug);
        if (pages <= 5) expect(seen, hasLength(genre.count));
        for (final sort in GenreSeriesSort.values) {
          final all = await repo.fetchGenrePage(genre.slug, sort: sort);
          if (pages <= 5) {
            expect(all.items.map((m) => m.id).toSet(), seen.toSet());
          }
        }
      }
      await expectLater(
        repo.fetchGenrePage('no-such-genre-20261026'),
        throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
      );
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'public schedule parses live for the shortest and longest range',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      addTearDown(() => client.close(force: true));
      final api = ApiScheduleRepository(client);
      final week = await api.fetch();
      expect(week, hasLength(minScheduleDays));
      expect(
        await api.fetch(days: maxScheduleDays),
        hasLength(maxScheduleDays),
      );
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'public trending parses live and names series the catalogue lists',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      final repo = ApiMangaRepository(
        client: client,
        publicClient: client,
        authenticatedClient: client,
      );
      addTearDown(repo.dispose);
      addTearDown(() => client.close(force: true));
      final week = await ApiTrendingRepository(client).week();
      expect(week.length, lessThanOrEqualTo(10));
      // Home drops a trending id the catalogue lacks, so one missing here
      // means a card that never shows.
      final listed = {for (final series in await repo.fetchAll()) series.id};
      expect(week.where((entry) => !listed.contains(entry.id)), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test('public Reader episodes by number match their chapter and the by-id payload', () async {
    final client = createApiDio(AppConfig.apiBaseUrl);
    addTearDown(() => client.close(force: true));
    Future<Map<String, dynamic>> get(String path) async =>
        (await client.get<Map<String, dynamic>>(path)).data!;
    final ids = [
      for (final row in (await client.get<List<dynamic>>('series')).data!)
        (row as Map)['id'] as String,
    ];
    for (final id in ids.take(3)) {
      final chapters =
          ((await get('episodes/series/$id?page=1&limit=50'))['items'] as List)
              .cast<Map<String, dynamic>>();
      for (final chapter in chapters.take(3)) {
        final reader = await get(
          'episodes/series/$id/reader/${chapter['number']}',
        );
        expect(reader['id'], chapter['id']);
        expect(reader['seriesId'], id);
        expect(reader['number'], chapter['number']);
        final pages = (reader['pages'] as List).cast<Map<String, dynamic>>();
        expect(pages, isNotEmpty);
        final order = pages.map((p) => p['pageNumber'] as int).toList();
        expect(order, [...order]..sort());
        // Never expect() on a URL: media URLs can be bearer capabilities.
        for (final page in pages) {
          expect(page['width'], greaterThan(0));
          expect(page['height'], greaterThan(0));
          final url = (page['readerImageUrl'] ?? page['imageUrl']) as String;
          expect(Uri.parse(url).scheme, anyOf('http', 'https'));
        }
        // Only private media carries an expiry; the app does not read it yet.
        final expires = reader['mediaExpiresAt'];
        if (expires != null) {
          expect(
            DateTime.parse(expires as String).isAfter(DateTime.now()),
            isTrue,
          );
        }
        final byId = await get('episodes/${chapter['id']}');
        expect(byId['id'], chapter['id']);
        expect(byId['seriesId'], id);
        expect(byId['readerRevision'], reader['readerRevision']);
        expect(
          (byId['pages'] as List).map((p) => (p as Map)['id']),
          pages.map((p) => p['id']),
        );
      }
    }
    final repo = ApiMangaRepository(
      client: client,
      publicClient: client,
      authenticatedClient: client,
    );
    addTearDown(repo.dispose);
    await expectLater(
      repo.fetchEpisode(ids.first, '00000000-0000-4000-8000-000000000000'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
    );
  }, timeout: const Timeout(Duration(minutes: 1)));

  test(
    'public chapter pages agree with the legacy array and the detail count',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      addTearDown(() => client.close(force: true));
      final ids = [
        for (final row in (await client.get<List<dynamic>>('series')).data!)
          (row as Map)['id'] as String,
      ];
      for (final id in ids.take(3)) {
        Future<Map<String, dynamic>> page(int page, int limit) async =>
            (await client.get<Map<String, dynamic>>(
              'episodes/series/$id',
              queryParameters: {'page': page, 'limit': limit},
            )).data!;
        final all = await page(1, 50);
        final items = (all['items'] as List).cast<Map<String, dynamic>>();
        expect(all['page'], 1, reason: id);
        expect(all['limit'], 50, reason: id);
        expect(all['hasNextPage'], all['page'] < all['totalPages']);
        for (final row in items) {
          expect(row['seriesId'], id);
          expect(row['isLocked'], isA<bool>());
          expect(row['hasLiked'], isA<bool>());
        }
        final detail = (await client.get<Map<String, dynamic>>('series/$id'))
            .data!;
        expect(all['total'], (detail['_count'] as Map)['episodes'], reason: id);
        // The legacy array is the shape the app avoids; it must list the same chapters.
        final legacy = (await client.get<List<dynamic>>('episodes/series/$id'))
            .data!;
        final ids50 = {for (final row in items) row['id']};
        expect({for (final row in legacy) (row as Map)['id']}, ids50);
        // Capped so a long series cannot burn the 500 per 15 min limit.
        if (items.length <= 5) {
          final walked = [
            for (var p = 1; p <= items.length; p++)
              for (final row in (await page(p, 1))['items'] as List)
                (row as Map)['id'],
          ];
          expect(walked.toSet(), ids50);
          expect(walked, hasLength(items.length));
          expect((await page(items.length + 1, 1))['items'], isEmpty);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'public reader ranking parses live and honours the documented limits',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      addTearDown(() => client.close(force: true));
      final repo = ApiRankRepository(client);
      final raw = (await client.get<Map<String, dynamic>>('ranking')).data!;
      expect(raw['success'], isTrue);
      final rows = (raw['data'] as List).cast<Map<String, dynamic>>();
      final users = await repo.fetchUsers();
      expect(users.map((u) => u.id), rows.map((r) => r['id']));
      if (users.isNotEmpty) expect(users.first.rank, 1);
      final points = users.map((u) => u.points).toList();
      expect(points, [...points]..sort((a, b) => b.compareTo(a)));
      // The server never rejects `limit`, so only a cap can show it is read.
      expect(await repo.fetchUsers(limit: 1), hasLength(lessThanOrEqualTo(1)));
      expect(
        await repo.fetchUsers(limit: 100),
        hasLength(lessThanOrEqualTo(100)),
      );
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  // No screen calls series/ranking (Home uses series/trending, its fixed
  // preview), so this pins the documented contract for when one does.
  test(
    'public series ranking follows the documented windows, order and paging',
    () async {
      final client = createApiDio(AppConfig.apiBaseUrl);
      addTearDown(() => client.close(force: true));
      Future<Map<String, dynamic>> ranking([
        Map<String, dynamic>? query,
      ]) async => (await client.get<Map<String, dynamic>>(
        'series/ranking',
        queryParameters: query,
      )).data!;
      final listed = {
        for (final row in (await client.get<List<dynamic>>('series')).data!)
          (row as Map)['id'],
      };
      late List<Object?> weekIds;
      late int weekTotal;
      for (final (period, days) in [('7d', 7), ('30d', 30)]) {
        final body = await ranking({'period': period});
        expect(body['period'], period);
        final start = DateTime.parse(body['windowStart'] as String);
        final end = DateTime.parse(body['windowEnd'] as String);
        expect(end.difference(start), Duration(days: days));
        expect(body['generatedAt'], body['windowEnd']);
        final items = (body['items'] as List).cast<Map<String, dynamic>>();
        expect(body['total'], greaterThanOrEqualTo(items.length));
        for (var i = 0; i < items.length; i++) {
          expect(items[i]['rank'], i + 1);
          expect(items[i]['periodViews'], greaterThan(0));
          expect(listed, contains(items[i]['id']));
          if (i == 0) continue;
          final (before, after) = (items[i - 1], items[i]);
          expect(
            before['periodViews'],
            greaterThanOrEqualTo(after['periodViews']),
          );
          if (before['periodViews'] == after['periodViews']) {
            expect(
              (before['id'] as String).compareTo(after['id'] as String),
              -1,
            );
          }
        }
        if (period == '7d') {
          weekIds = [for (final row in items) row['id']];
          weekTotal = body['total'] as int;
        }
      }
      // Capped so a busy catalogue cannot burn the 500 per 15 min limit.
      if (weekTotal <= 5) {
        final walked = [
          for (var page = 1; page <= weekTotal; page++)
            for (final row
                in (await ranking({'limit': 1, 'page': page}))['items'] as List)
              (row as Map)['id'],
        ];
        expect(walked, weekIds);
        final past = await ranking({'limit': 1, 'page': weekTotal + 1});
        expect(past['items'], isEmpty);
        expect(past['total'], weekTotal);
      }
      for (final query in [
        {'period': 'bogus'},
        {'limit': 51},
        {'page': 0},
      ]) {
        await expectLater(
          ranking(query),
          throwsA(
            isA<DioException>()
                .having((e) => e.response?.statusCode, 'status', 400)
                .having(
                  (e) => (e.response?.data as Map)['code'],
                  'code',
                  'VALIDATION_ERROR',
                ),
          ),
          reason: '$query',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
