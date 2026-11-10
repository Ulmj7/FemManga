import 'package:flutter/foundation.dart';

import '../../core/catalog.dart';
import '../../core/home_feed_data.dart' as feed;
import '../../features/manga/domain/manga.dart';
import '../../features/manga/domain/manga_repository.dart';
import '../../features/manga/presentation/manga_labels.dart';

/// Loads manga from [repository] and maps it onto the homepage catalog.
///
/// An empty result keeps the homepage's neutral preview; a failure shows the
/// feed error state instead of crashing startup.
Future<CatalogRepository> loadCatalog(MangaRepository repository) async {
  try {
    final manga = await repository.fetchAll();
    return manga.isEmpty ? const LocalCatalog() : catalogFromManga(manga);
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack, library: 'catalog'),
    );
    return const LocalCatalog(
      home: feed.HomeFeedData(state: feed.FeedState.error),
    );
  }
}

/// Maps manga-module data onto the homepage contracts (theater, home rows,
/// detail).
///
/// Membership rules: new releases = `isNew`, latest chapters = catalog order,
/// recommendations = rating order, completed = completed status.
/// Keep full groups here; Home applies its own presentation limit.
CatalogRepository catalogFromManga(List<Manga> manga) {
  final byRating = [...manga]..sort((a, b) => b.rating.compareTo(a.rating));
  return LocalCatalog(
    manga: [for (final item in manga) _detail(item)],
    featuredIds: [for (final item in manga) item.id],
    reels: [
      if (manga.any((item) => item.id == 'time-whisper'))
        const ReelItem(
          id: 'farewell-eri',
          mangaId: 'time-whisper',
          video: MediaRef('assets/videos/farewell_eri.mp4'),
        ),
    ],
    home: feed.HomeFeedData(
      continueReading: [
        for (final entry in manga.take(4).indexed)
          feed.ContinueReadingItem(
            mangaId: entry.$2.id,
            title: entry.$2.title,
            posterAssetPath: entry.$2.coverPath,
            chapterLabel: 'Бүлэг ${entry.$2.chapterCount}',
            progress: const [.72, .48, .31, .18][entry.$1],
          ),
      ],
      readerNotes: _readerNotes(manga),
      newReleases: [
        for (final item in manga.where((m) => m.isNew)) _preview(item),
      ],
      latestChapters: [for (final item in manga) _preview(item, chapter: true)],
      recommendations: [for (final item in byRating) _preview(item)],
      completed: [
        for (final item in manga.where(
          (m) => m.status == MangaStatus.completed,
        ))
          _preview(item),
      ],
    ),
  );
}

List<feed.ReaderNote> _readerNotes(List<Manga> manga) {
  if (manga.isEmpty) return const [];
  final comments = [
    (
      'Саруул',
      'Зураглал нь үнэхээр гоё, дараагийн бүлгийг тэсэн ядан хүлээж байна!',
      'assets/images/comments/saruul.jpg',
      '1 өдрийн өмнө',
    ),
    (
      'Номин',
      'Дүрүүдийн харилцаа маш сонирхолтой өрнөж байна.',
      'assets/images/comments/nomin.jpg',
      '6 цагийн өмнө',
    ),
    (
      'Ану',
      'Энэ хэсгийн төгсгөл намайг бүр гайхшрууллаа.',
      'assets/images/comments/anu.jpg',
      '2 өдрийн өмнө',
    ),
    (
      'Мишээл',
      'Орой уншиж эхлээд зогсож чадсангүй, үнэхээр гоё манга байна.',
      'assets/images/comments/saruul.jpg',
      '3 өдрийн өмнө',
    ),
  ];
  return [
    for (final entry in comments.indexed)
      feed.ReaderNote(
        id: 'home-note-${entry.$1 + 1}',
        userId: 'reader-${entry.$1 + 1}',
        displayName: entry.$2.$1,
        comment: entry.$2.$2,
        mangaId: manga[entry.$1 % manga.length].id,
        mangaTitle: manga[entry.$1 % manga.length].title,
        avatarAssetPath: entry.$2.$3,
        mangaCoverAssetPath: manga[entry.$1 % manga.length].coverPath,
        publishedTimeLabel: entry.$2.$4,
      ),
  ];
}

MangaDetailData _detail(Manga item) => MangaDetailData(
  id: item.id,
  title: item.title,
  cover: item.coverPath.isEmpty
      ? null
      : MediaRef(item.coverPath, asset: !_isRemote(item.coverPath)),
  heroBackground: _media(item.heroBackgroundPath),
  heroForeground: _media(item.heroForegroundPath),
  description: item.description,
  summaryLead: item.summaryLead,
  informationKeywords: item.informationKeywords,
  author: item.author,
  artist: item.artist,
  translator: item.translator,
  editor: item.editor,
  typesetter: item.typesetter,
  publisher: item.publisher,
  uploadedBy: item.uploadedBy,
  releaseSchedule: item.releaseSchedule,
  accessLabel: item.accessLabel,
  views: item.views,
  featuredVideo: item.featuredVideo == null
      ? null
      : ExternalVideoPreview(
          url: item.featuredVideo!.url,
          thumbnail: MediaRef(
            item.featuredVideo!.thumbnailPath,
            asset: !_isRemote(item.featuredVideo!.thumbnailPath),
          ),
          title: item.featuredVideo!.title,
          duration: item.featuredVideo!.duration,
        ),
  status: item.status.label,
  nextRelease: item.nextRelease,
  genres: [for (final genre in item.genres) genre.label],
  ranking: '★ ${item.rating.toStringAsFixed(1)} · mock үнэлгээ',
  chapters: [
    for (var number = 1; number <= item.chapterCount; number++)
      ChapterSummary(
        id: '${item.id}-ch-$number',
        number: number,
        title: '$number-р бүлэг',
        access: ChapterAccess.free,
        pages: _demoPages(item.id, number),
        publishedAt: DateTime(
          2026,
          7,
          12,
        ).subtract(Duration(days: (item.chapterCount - number) * 7)),
      ),
  ],
  comments: _demoComments(item),
);

const _chapterOne = <(String, double)>[
  ('assets/images/manga_detail/demo_chapters/chapter1/0001-1.jpg', 1290 / 5444),
  ('assets/images/manga_detail/demo_chapters/chapter1/0005-5.jpg', 824 / 6325),
  ('assets/images/manga_detail/demo_chapters/chapter1/0006-6.jpg', 1290 / 3522),
  ('assets/images/manga_detail/demo_chapters/chapter1/0008-8.jpg', 1290 / 2969),
  (
    'assets/images/manga_detail/demo_chapters/chapter1/0013-13.jpg',
    1290 / 2927,
  ),
];

const _chapterTwo = <(String, double)>[
  (
    'assets/images/manga_detail/demo_chapters/chapter2/0001-IMG_8134.jpg',
    690 / 1600,
  ),
  (
    'assets/images/manga_detail/demo_chapters/chapter2/0002-IMG_8135.jpg',
    690 / 1600,
  ),
  (
    'assets/images/manga_detail/demo_chapters/chapter2/0003-IMG_8136.jpg',
    690 / 1600,
  ),
  (
    'assets/images/manga_detail/demo_chapters/chapter2/0004-IMG_8137.jpg',
    690 / 1600,
  ),
  (
    'assets/images/manga_detail/demo_chapters/chapter2/0005-IMG_8138.jpg',
    690 / 1245,
  ),
];

List<ChapterPage> _demoPages(String mangaId, int chapterNumber) {
  final source = chapterNumber.isOdd ? _chapterOne : _chapterTwo;
  return [
    for (final entry in source.indexed)
      ChapterPage(
        '$mangaId-ch-$chapterNumber-page-${entry.$1 + 1}',
        MediaRef(entry.$2.$1),
        aspectRatio: entry.$2.$2,
      ),
  ];
}

List<MangaCommentSummary> _demoComments(Manga item) => [
  MangaCommentSummary(
    author: 'Саруул',
    text:
        '${item.title} үнэхээр сонирхолтой эхэллээ. Дараагийн бүлгийг хүлээж байна!',
    createdAt: DateTime(2026, 9, 21),
    likes: 48,
    dislikes: 1,
    replyItems: demoCommentReplies('${item.id}:saruul', 'Саруул'),
    best: true,
    chapterLabel: '1-р бүлэг',
  ),
  MangaCommentSummary(
    author: 'Номин',
    text: 'Зураглал, өнгөний шийдэл нь маш гоё болжээ.',
    createdAt: DateTime(2026, 9, 18),
    likes: 27,
    dislikes: 0,
    replyItems: demoCommentReplies('${item.id}:nomin', 'Номин'),
    chapterLabel: '2-р бүлэг',
  ),
  MangaCommentSummary(
    author: 'Ану',
    text: 'Дүрүүдийн харилцаа цааш яаж өрнөх бол?',
    replyItems: demoCommentReplies('${item.id}:anu', 'Ану'),
    createdAt: DateTime(2026, 9, 14),
    likes: 15,
    dislikes: 0,
    chapterLabel: '3-р бүлэг',
  ),
];

MediaRef? _media(String? path) => path == null || path.isEmpty
    ? null
    : MediaRef(path, asset: !_isRemote(path));

feed.MangaPreview _preview(Manga item, {bool chapter = false}) =>
    feed.MangaPreview(
      id: item.id,
      title: item.title,
      posterAssetPath: item.coverPath.isEmpty ? null : item.coverPath,
      status: switch (item.status) {
        MangaStatus.completed => feed.MangaStatus.completed,
        MangaStatus.incomplete => feed.MangaStatus.incomplete,
        MangaStatus.ongoing => feed.MangaStatus.ongoing,
      },
      chapterLabel: chapter ? 'Бүлэг ${item.chapterCount}' : null,
    );

bool _isRemote(String path) =>
    path.startsWith('http://') || path.startsWith('https://');
