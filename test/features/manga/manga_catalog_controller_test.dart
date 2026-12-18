import 'dart:async';

import 'package:dollsmanga_mobile_app/features/manga/application/manga_catalog_controller.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga_filter.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const _catalog = [
  Manga(
    id: 'moonlit',
    title: 'Moonlit Realm',
    subtitle: 'The Silver Keeper',
    coverPath: '',
    status: MangaStatus.ongoing,
    genres: {MangaGenre.fantasy, MangaGenre.romance},
    chapterCount: 12,
    rating: 4.8,
  ),
  Manga(
    id: 'forge',
    title: 'Moon Forge',
    subtitle: 'Flame Chronicle',
    coverPath: '',
    status: MangaStatus.completed,
    genres: {MangaGenre.fantasy, MangaGenre.action},
    chapterCount: 24,
    rating: 4.6,
  ),
  Manga(
    id: 'garden',
    title: 'Night Garden',
    subtitle: 'A Letter in Spring',
    coverPath: '',
    status: MangaStatus.incomplete,
    genres: {MangaGenre.romance},
    chapterCount: 7,
    rating: 4.4,
  ),
  Manga(
    id: 'wind',
    title: 'Мөнгөн салхи',
    subtitle: 'Azure Sky',
    coverPath: '',
    status: MangaStatus.ongoing,
    genres: {MangaGenre.fantasy},
    chapterCount: 3,
    rating: 4.7,
  ),
];

class _ControlledRepository implements MangaRepository {
  final requests = <Completer<List<Manga>>>[];

  @override
  Future<List<Manga>> fetchAll() {
    final request = Completer<List<Manga>>();
    requests.add(request);
    return request.future;
  }
}

List<String> _visibleIds(MangaCatalogController controller) =>
    controller.visibleManga.map((manga) => manga.id).toList();

void main() {
  late _ControlledRepository repository;
  late MangaCatalogController controller;

  setUp(() {
    repository = _ControlledRepository();
    controller = MangaCatalogController(repository);
  });

  Future<void> loadCatalog() async {
    final load = controller.load();
    repository.requests.last.complete(_catalog);
    await load;
  }

  test('refresh keeps the current list on failure and coalesces overlapping requests', () async {
    addTearDown(controller.dispose);
    await loadCatalog();
    final refresh = controller.refresh();
    await controller.refresh();
    expect(repository.requests, hasLength(2));
    expect(controller.isLoading, isFalse);
    repository.requests.last.completeError(StateError('Network unavailable'));
    await refresh;
    expect(_visibleIds(controller), ['moonlit', 'forge', 'garden', 'wind']);

    final retry = controller.refresh();
    repository.requests.last.complete([_catalog.last]);
    await retry;
    expect(_visibleIds(controller), ['wind']);
  });

  test(
    'load exposes loading and then the injected repository catalog',
    () async {
      addTearDown(controller.dispose);
      final loadingStates = <bool>[];
      controller.addListener(() => loadingStates.add(controller.isLoading));

      expect(controller.isLoading, isFalse);
      expect(controller.totalCount, 0);
      expect(controller.error, isNull);

      final load = controller.load();
      expect(repository.requests, hasLength(1));
      expect(controller.isLoading, isTrue);
      expect(controller.visibleManga, isEmpty);

      repository.requests.single.complete(_catalog);
      await load;

      expect(controller.isLoading, isFalse);
      expect(controller.error, isNull);
      expect(controller.totalCount, 4);
      expect(_visibleIds(controller), ['moonlit', 'forge', 'garden', 'wind']);
      expect(loadingStates, [true, false]);
    },
  );

  test(
    'repository failure is recoverable by retry without losing query',
    () async {
      addTearDown(controller.dispose);
      controller.setQuery('moon');

      final failedLoad = controller.load();
      repository.requests.single.completeError(StateError('Unavailable'));
      await failedLoad;

      expect(controller.isLoading, isFalse);
      expect(controller.error, 'Манганы жагсаалтыг ачаалж чадсангүй.');
      expect(controller.totalCount, 0);
      expect(controller.visibleManga, isEmpty);
      expect(controller.filter.query, 'moon');

      final retry = controller.load();
      expect(repository.requests, hasLength(2));
      expect(controller.isLoading, isTrue);
      expect(controller.error, isNull);
      repository.requests.last.complete(_catalog);
      await retry;

      expect(controller.error, isNull);
      expect(controller.isLoading, isFalse);
      expect(controller.filter.query, 'moon');
      expect(_visibleIds(controller), ['moonlit', 'forge']);
    },
  );

  test(
    'completing a load after dispose does not notify or retain results',
    () async {
      var notifications = 0;
      controller.addListener(() => notifications++);
      final load = controller.load();
      expect(notifications, 1);

      controller.dispose();
      repository.requests.single.complete(_catalog);
      await load;

      expect(notifications, 1);
      expect(controller.totalCount, 0);
      expect(controller.visibleManga, isEmpty);
    },
  );

  test('repository error after dispose is handled without notifying', () async {
    var notifications = 0;
    controller.addListener(() => notifications++);
    final load = controller.load();
    controller.dispose();

    repository.requests.single.completeError(StateError('Late failure'));
    await load;

    expect(notifications, 1);
    expect(controller.error, isNull);
  });

  test(
    'resetFilters preserves query and clearFilters retains its old contract',
    () async {
      addTearDown(controller.dispose);
      await loadCatalog();
      controller.setQuery('  Moon  ');
      controller.setStatus(MangaStatusFilter.ongoing);
      controller.toggleGenre(MangaGenre.romance);
      expect(_visibleIds(controller), ['moonlit']);

      controller.resetFilters();

      expect(controller.filter.query, '  Moon  ');
      expect(controller.filter.status, MangaStatusFilter.all);
      expect(controller.filter.genres, isEmpty);
      expect(_visibleIds(controller), ['moonlit', 'forge']);

      controller.setStatus(MangaStatusFilter.completed);
      controller.toggleGenre(MangaGenre.fantasy);
      controller.clearFilters();

      expect(controller.filter.query, isEmpty);
      expect(controller.filter.status, MangaStatusFilter.all);
      expect(controller.filter.genres, isEmpty);
      expect(controller.visibleManga, hasLength(4));
    },
  );

  test(
    'setGenre atomically replaces genres while preserving query and status',
    () async {
      addTearDown(controller.dispose);
      await loadCatalog();
      controller.setQuery('  Moon  ');
      controller.setStatus(MangaStatusFilter.completed);
      controller.toggleGenre(MangaGenre.fantasy);
      controller.toggleGenre(MangaGenre.romance);
      expect(controller.visibleManga, isEmpty);

      final observedGenres = <Set<MangaGenre>>[];
      controller.addListener(
        () => observedGenres.add({...controller.filter.genres}),
      );

      controller.setGenre(MangaGenre.action);

      expect(controller.filter.query, '  Moon  ');
      expect(controller.filter.status, MangaStatusFilter.completed);
      expect(controller.filter.genres, {MangaGenre.action});
      expect(_visibleIds(controller), ['forge']);
      expect(observedGenres, [
        <MangaGenre>{MangaGenre.action},
      ]);

      controller.setGenre(MangaGenre.romance);

      expect(controller.filter.genres, {MangaGenre.romance});
      expect(controller.visibleManga, isEmpty);
      expect(observedGenres, [
        <MangaGenre>{MangaGenre.action},
        <MangaGenre>{MangaGenre.romance},
      ]);

      controller.setGenre(null);

      expect(controller.filter.query, '  Moon  ');
      expect(controller.filter.status, MangaStatusFilter.completed);
      expect(controller.filter.genres, isEmpty);
      expect(_visibleIds(controller), ['forge']);
      expect(observedGenres, [
        <MangaGenre>{MangaGenre.action},
        <MangaGenre>{MangaGenre.romance},
        <MangaGenre>{},
      ]);
    },
  );

  test('toggleGenre keeps AND semantics after setGenre', () async {
    addTearDown(controller.dispose);
    await loadCatalog();

    controller.setGenre(MangaGenre.fantasy);
    expect(_visibleIds(controller), ['moonlit', 'forge', 'wind']);

    controller.toggleGenre(MangaGenre.romance);
    expect(controller.filter.genres, {MangaGenre.fantasy, MangaGenre.romance});
    expect(_visibleIds(controller), ['moonlit']);

    controller.toggleGenre(MangaGenre.fantasy);
    expect(controller.filter.genres, {MangaGenre.romance});
    expect(_visibleIds(controller), ['moonlit', 'garden']);
  });

  test(
    'title and subtitle matching ignores case and surrounding whitespace',
    () async {
      addTearDown(controller.dispose);
      await loadCatalog();

      controller.setQuery('  mOoN  ');
      expect(_visibleIds(controller), ['moonlit', 'forge']);

      controller.setQuery('  SILVER keeper\n');
      expect(_visibleIds(controller), ['moonlit']);

      controller.setQuery('  МӨНГӨН  ');
      expect(_visibleIds(controller), ['wind']);

      controller.setQuery('does not exist');
      expect(controller.visibleManga, isEmpty);
    },
  );

  test(
    'status is single selection and genre combinations require every genre',
    () async {
      addTearDown(controller.dispose);
      await loadCatalog();

      controller.setStatus(MangaStatusFilter.ongoing);
      expect(_visibleIds(controller), ['moonlit', 'wind']);
      controller.setStatus(MangaStatusFilter.completed);
      expect(_visibleIds(controller), ['forge']);
      controller.setStatus(MangaStatusFilter.incomplete);
      expect(_visibleIds(controller), ['garden']);
      controller.setStatus(MangaStatusFilter.all);

      controller.toggleGenre(MangaGenre.fantasy);
      expect(_visibleIds(controller), ['moonlit', 'forge', 'wind']);
      controller.toggleGenre(MangaGenre.romance);
      expect(_visibleIds(controller), ['moonlit']);

      controller.setStatus(MangaStatusFilter.completed);
      expect(controller.visibleManga, isEmpty);
      controller.toggleGenre(MangaGenre.romance);
      expect(_visibleIds(controller), ['forge']);

      controller.toggleGenre(MangaGenre.fantasy);
      expect(controller.filter.genres, isEmpty);
      expect(_visibleIds(controller), ['forge']);
    },
  );
}
