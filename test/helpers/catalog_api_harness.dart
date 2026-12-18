import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/network/api_client.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/api_manga_repository.dart';

import 'mobile_auth_harness.dart';

class CatalogHarness {
  CatalogHarness({this.liveRefresh = false});

  final bool liveRefresh;
  static const seriesA = '11111111-1111-4111-8111-111111111111';
  static const seriesB = '22222222-2222-4222-8222-222222222222';
  static const episodeA = '33333333-3333-4333-8333-333333333333';
  static const episodeB = '44444444-4444-4444-8444-444444444444';
  final auth = AuthHarness();
  final requests = <RequestOptions>[];
  FutureOr<ResponseBody> Function(RequestOptions)? handler;
  late final client = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle);
  late final publicClient = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle);
  late final authenticatedClient = createApiDio('https://example.test/api')
    ..httpClientAdapter = AuthAdapter(_handle)
    ..interceptors.clear();
  late final repo = _repository();
  ApiMangaRepository _repository() {
    authenticateApiDio(client, auth.auth, optional: true);
    authenticateApiDio(authenticatedClient, auth.auth);
    return ApiMangaRepository(
      client: client,
      publicClient: publicClient,
      authenticatedClient: authenticatedClient,
      liveRefresh: liveRefresh,
    );
  }

  static Map<String, dynamic> status({bool completed = false}) => {
    'id': completed ? 'status-completed' : 'status-ongoing',
    'name': completed ? 'Дууссан' : 'Үргэлжилж буй',
    'color': '#555B5F',
    'sortOrder': completed ? 1 : 2,
    'isDefault': !completed,
    'isCompleted': completed,
  };

  static Map<String, dynamic> series({
    String id = seriesA,
    String title = 'Сарны манга',
    bool completed = false,
  }) => {
    'id': id,
    'title': title,
    'description': 'Серверийн тайлбар',
    'thumbnail': '',
    'banner': '',
    'heroImageMode': 'THUMBNAIL',
    'status': status(completed: completed),
    'views': 123,
    'followers': 9,
    'isAdult': true,
    'chatEnabled': false,
    'author': 'Зохиогч',
    'translator': 'Орчуулагч',
    'genres': [
      {
        'genre': {
          'id': 'genre-one',
          'slug': 'custom-genre',
          'name': 'Онцгой төрөл',
        },
      },
    ],
  };

  static Map<String, dynamic> episode({
    String id = episodeA,
    num n = 1,
    bool pages = false,
  }) => {
    'id': id,
    'seriesId': seriesA,
    'number': n,
    'title': 'Бүлэг $n',
    'status': 'PUBLISHED',
    'publishedAt': '2026-10-24T00:00:00.000Z',
    'likeCount': 2,
    'series': series(),
    if (pages)
      'pages': [
        {
          'id': 'page-2',
          'pageNumber': 2,
          'width': 720,
          'height': 1440,
          'imageUrl': 'https://img.example.test/2.jpg',
        },
        {
          'id': 'page-1',
          'pageNumber': 1,
          'width': 720,
          'height': 1100,
          'imageUrl': 'https://img.example.test/1.jpg',
          'readerImageUrl': 'https://img.example.test/reader-1.webp',
        },
      ],
  };

  ResponseBody respond(RequestOptions request) {
    final path = request.path;
    if (path == 'genres') {
      return authReply([
        {
          'id': 'genre-one',
          'slug': 'custom-genre',
          'name': 'Онцгой төрөл',
          'count': 2,
        },
        {
          'id': 'genre-zero',
          'slug': 'empty-genre',
          'name': 'Хоосон төрөл',
          'count': 0,
        },
      ]);
    }
    if (path == 'series/genres') {
      return authReply([
        {'id': 'genre-one', 'name': 'Онцгой төрөл', 'count': 2},
      ]);
    }
    if (path.startsWith('genres/')) {
      return authReply({
        'genre': {
          'id': 'genre-one',
          'slug': Uri.decodeComponent(path.split('/')[1]),
          'name': 'Онцгой төрөл',
        },
        'items': [series(), series(id: seriesB, title: 'Хоёр дахь')],
        'page': request.queryParameters['page'],
        'limit': request.queryParameters['limit'],
        'total': 2,
        'totalPages': 1,
        'hasNextPage': false,
      });
    }
    if (path.endsWith('/like') && request.method == 'PUT') {
      final liked = (request.data as Map)['liked'] as bool;
      return authReply({
        'episodeId': path.split('/')[1],
        'seriesId': seriesA,
        'liked': liked,
        'hasLiked': liked,
        'likeCount': liked ? 9 : 8,
      });
    }
    if (path.contains('/reader/')) {
      final n = num.parse(path.split('/').last);
      return authReply(episode(n: n, pages: true));
    }
    if (path == 'series-statuses') {
      return authReply([status(), status(completed: true)]);
    }
    if (path == 'curation/home') {
      return authReply({
        'sections': {
          'HERO': [
            {'position': 2, 'series': series(id: seriesB, title: 'Хоёр дахь')},
            {'position': 1, 'series': series()},
          ],
          'RECOMMENDED': [
            {'position': 1, 'series': series(id: seriesB, title: 'Хоёр дахь')},
          ],
          'LATEST_CHAPTER': [
            {'position': 1, 'series': series()},
          ],
          'COMPLETED': [],
        },
      });
    }
    if (path == 'series') {
      if (request.queryParameters['q'] == 'none' ||
          request.queryParameters['status'] == 'status-completed') {
        return authReply([]);
      }
      return authReply([series(), series(id: seriesB, title: 'Хоёр дахь')]);
    }
    if (path == 'episodes/latest') {
      return authReply([episode(id: episodeB, n: 15), episode()]);
    }
    if (path.startsWith('episodes/series/')) {
      return authReply([episode(), episode(id: episodeB, n: 15)]);
    }
    if (path == 'series/$seriesA') {
      return authReply({
        ...series(),
        '_count': {'episodes': 2},
      });
    }
    if (path == 'episodes/$episodeA') return authReply(episode(pages: true));
    if (path == 'episodes/$episodeB') {
      return authReply(episode(id: episodeB, n: 15, pages: true));
    }
    return authReply({
      'message': 'Олдсонгүй',
      'code': 'NOT_FOUND',
    }, status: 404);
  }

  FutureOr<ResponseBody> _handle(RequestOptions request) {
    requests.add(
      request.copyWith(headers: Map<String, dynamic>.of(request.headers)),
    );
    return handler?.call(request) ?? respond(request);
  }

  List<RequestOptions> calls(String path) =>
      requests.where((r) => r.path == path).toList();
  void dispose() {
    repo.dispose();
    authenticatedClient.close(force: true);
    auth.auth.dispose();
  }
}
