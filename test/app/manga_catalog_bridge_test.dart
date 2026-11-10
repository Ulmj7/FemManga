import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/home_feed_data.dart' as feed;
import 'package:dollsmanga_mobile_app/features/manga/data/empty_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga.dart';
import 'package:dollsmanga_mobile_app/features/manga/domain/manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/data/mock_ranking.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailingRepository implements MangaRepository {
  @override
  Future<List<Manga>> fetchAll() async => throw StateError('offline');
}

void main() {
  final catalog = catalogFromManga(MockMangaRepository.items);

  test('supplied reel resolves to its manga and bundled video', () {
    final reel = catalog.reels.single;
    expect(reel.id, 'farewell-eri');
    expect(reel.mangaId, 'time-whisper');
    expect(catalog.find(reel.mangaId), isNotNull);
    expect(reel.video.asset, isTrue);
    expect(reel.video.location, 'assets/videos/farewell_eri.mp4');
  });

  test('missing associated manga does not create an orphan reel', () {
    final withoutEri = catalogFromManga(
      MockMangaRepository.items
          .where((item) => item.id != 'time-whisper')
          .toList(),
    );
    expect(withoutEri.reels, isEmpty);
  });

  test('mock manga maps to detail and supplied preview stays readable', () {
    expect(catalog.manga, hasLength(15));
    final heir = catalog.find('moonlit-heir')!;
    expect(heir.cover?.location, 'assets/images/home/manga-cover-2.webp');
    expect(heir.cover?.asset, isTrue);
    expect(heir.status, 'Үргэлжилж буй');
    expect(heir.genres, containsAll(['Уран зөгнөлт', 'Хайр дурлал']));
    expect(heir.chapters, hasLength(6));
    expect(heir.chapters.every((c) => c.readable), isTrue);
    expect(heir.nextRelease, DateTime(2026, 10, 3, 20));
    final preview = catalog.find('time-whisper')!;
    expect(preview.chapters.first.access, ChapterAccess.free);
    expect(preview.chapters.first.pages, hasLength(5));
  });

  test('home rows follow the mock membership rules', () {
    final home = catalog.home;
    expect(home.previewPlaceholders, isFalse);
    expect(home.newReleases.map((m) => m.id), [
      'moonlit-heir',
      'exiled-queen',
      'spring-letter',
      'golden-crown',
    ]);
    expect(home.newReleases[2].status, feed.MangaStatus.incomplete);
    expect(home.latestChapters, hasLength(15));
    expect(home.latestChapters.first.chapterLabel, 'Бүлэг 6');
    expect(home.recommendations, hasLength(15));
    expect(
      home.latestChapters.map((m) => m.id),
      MockMangaRepository.items.map((m) => m.id),
    );
    final byRating = [...MockMangaRepository.items]
      ..sort((a, b) => b.rating.compareTo(a.rating));
    expect(home.recommendations.map((m) => m.id), byRating.map((m) => m.id));
    expect(home.completed.map((m) => m.id), [
      'exiled-queen',
      'time-whisper',
      'azure-dragon',
      'royal-chef',
    ]);
    expect(home.readerNotes, hasLength(4));
    expect(home.readerNotes.first.displayName, 'Саруул');
    expect(
      home.readerNotes.first.avatarAssetPath,
      'assets/images/comments/saruul.jpg',
    );
    expect(home.readerNotes.first.mangaCoverAssetPath, isNotEmpty);
    expect(home.readerNotes.first.publishedTimeLabel, '1 өдрийн өмнө');
  });

  test('theater ids resolve to catalog entries with artwork', () {
    expect(catalog.featuredIds, hasLength(15));
    for (final id in catalog.featuredIds) {
      expect(catalog.find(id)?.cover?.asset, isTrue, reason: id);
    }
  });

  test(
    'poster titles and the restored weekly five resolve to their own manga',
    () {
      const titles = {
        'moonlit-heir': 'Гүнтний хүүхэд хэрэгтэй',
        'exiled-queen': 'Мартагдсан хээр тал',
        'spring-letter': 'Нууц хэт таатай',
        'golden-crown': 'Аав аа, би гэрлэхийг хүсэхгүй байна!',
        'cloud-guardian': 'Нөхрөө хэрхэн өөрийн талд оруулах вэ?',
        'why-is-no-one-on-my-side': 'Яагаад хэн ч миний талд байдаггүй юм бэ?',
        'toxic-husband': 'Хорон нөхөр',
        'the-broken-ring': 'Өвдэрхий бөгж: Энэ гэрлэлт бүтэлгүйтэх болно',
      };
      for (final entry in titles.entries) {
        expect(catalog.find(entry.key)!.title, entry.value);
      }
      expect(MockRanking.week.take(5).map((entry) => entry.id), [
        'why-is-no-one-on-my-side',
        'cloud-guardian',
        'toxic-husband',
        'golden-crown',
        'the-broken-ring',
      ]);
      for (final entry in MockRanking.week.take(5)) {
        final detail = catalog.find(entry.id)!;
        expect(detail.title, entry.title);
        expect(detail.cover!.location, entry.coverPath);
      }
      expect(catalog.manga.map((manga) => manga.id).toSet(), hasLength(15));
      for (final id in [
        'why-is-no-one-on-my-side',
        'toxic-husband',
        'the-broken-ring',
      ]) {
        final manga = catalog.find(id)!;
        expect(manga.chapters, isEmpty);
        expect(manga.heroBackground, isNull);
        expect(manga.heroForeground, isNull);
        expect(manga.featuredVideo, isNull);
        expect(manga.author, isNull);
      }
    },
  );

  test(
    'all mock details deliberately keep the original shared description',
    () {
      expect(
        MockMangaRepository.demoDescription,
        startsWith('Ээжийнхээ хүсэлтээр Юта'),
      );
      expect(MockMangaRepository.demoDescription.split('\n\n'), hasLength(3));
      for (final manga in MockMangaRepository.items) {
        expect(manga.description, MockMangaRepository.demoDescription);
        expect(
          catalog.find(manga.id)!.description,
          MockMangaRepository.demoDescription,
        );
      }
    },
  );

  test('empty repository keeps the neutral homepage preview', () async {
    final empty = await loadCatalog(const EmptyMangaRepository());
    expect(empty.manga, isEmpty);
    expect(empty.home.previewPlaceholders, isTrue);
  });

  test(
    'detail metadata belongs to each manga and missing values stay empty',
    () {
      for (final manga in MockMangaRepository.items) {
        final detail = catalog.find(manga.id)!;
        expect(detail.title, manga.title);
        expect(detail.cover?.location, manga.coverPath);
        expect(detail.description, manga.description);
        expect(detail.summaryLead, manga.summaryLead);
        expect(detail.informationKeywords, manga.informationKeywords);
        expect(detail.author, manga.author);
        expect(detail.artist, manga.artist);
        expect(detail.publisher, manga.publisher);
        expect(detail.translator, manga.translator);
        expect(detail.editor, manga.editor);
        expect(detail.typesetter, manga.typesetter);
        expect(detail.releaseSchedule, manga.releaseSchedule);
        expect(detail.accessLabel, manga.accessLabel);
        expect(detail.views, manga.views);
      }
      final missing = catalogFromManga(const [
        Manga(
          id: 'missing',
          title: 'Missing',
          subtitle: '',
          coverPath: '',
          status: MangaStatus.ongoing,
          genres: {},
          chapterCount: 0,
          rating: 0,
        ),
      ]).manga.single;
      expect(missing.cover, isNull);
      expect(missing.description, isNull);
      expect(missing.author, isNull);
      expect(missing.publisher, isNull);
      expect(missing.views, isNull);
    },
  );

  test('failing repository shows the feed error and reports it', () async {
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    try {
      final failed = await loadCatalog(_FailingRepository());
      expect(failed.home.state, feed.FeedState.error);
    } finally {
      FlutterError.onError = previous;
    }
    expect(reported, hasLength(1));
  });
}
