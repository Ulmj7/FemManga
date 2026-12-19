import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home_feed_data.dart';
import 'episode_like.dart';

String chapterNumberLabel(num value) => value == value.truncateToDouble()
    ? value.toInt().toString()
    : value.toString();

enum ChapterAccess { free, purchased, locked }

enum DownloadStatus { queued, downloading, paused, failed, completed }

class MediaRef {
  const MediaRef(this.location, {this.asset = true});
  final String location;
  final bool asset;
}

class ChapterPage {
  const ChapterPage(this.id, this.image, {required this.aspectRatio});
  final String id;
  final MediaRef image;
  final double aspectRatio;
}

class ChapterSummary {
  const ChapterSummary({
    required this.id,
    required this.number,
    this.title,
    this.access = ChapterAccess.locked,
    this.pages = const [],
    this.audio,
    this.thumbnail,
    this.publishedAt,
    this.likes,
    this.requiresAccessCheck = false,
    this.hasLiked = false,
    this.readerRevision,
    this.readerContextComplete = false,
  });
  final String id;
  final num number;
  String get numberLabel => chapterNumberLabel(number);
  final bool hasLiked, readerContextComplete;
  final String? readerRevision;
  final String? title;
  final ChapterAccess access;
  final List<ChapterPage> pages;
  final MediaRef? audio;
  final MediaRef? thumbnail;
  final DateTime? publishedAt;
  final int? likes;
  final bool requiresAccessCheck;
  bool get readable => access != ChapterAccess.locked || requiresAccessCheck;
  bool get offline => pages.isNotEmpty && pages.every((p) => p.image.asset);

  ChapterSummary withLike(EpisodeLike state) => ChapterSummary(
    id: id,
    number: number,
    title: title,
    access: access,
    pages: pages,
    audio: audio,
    thumbnail: thumbnail,
    publishedAt: publishedAt,
    requiresAccessCheck: requiresAccessCheck,
    likes: state.likeCount,
    hasLiked: state.liked,
    readerRevision: readerRevision,
    readerContextComplete: readerContextComplete,
  );
}

/// A publisher can supply the first uploaded image as [ChapterSummary.thumbnail].
/// Legacy chapters without one use their own manga's artwork, not demo pages.
MediaRef? chapterCoverFor(MangaDetailData manga, ChapterSummary chapter) =>
    chapter.thumbnail ?? manga.cover ?? manga.heroBackground;

class DetailThemeOverride {
  const DetailThemeOverride({
    required this.background,
    required this.accent,
    this.foreground = const Color(0xFFF8FAFC),
    this.surface,
  });

  final Color background;
  final Color accent;
  final Color foreground;
  final Color? surface;
}

class ExternalVideoPreview {
  const ExternalVideoPreview({
    required this.url,
    required this.thumbnail,
    required this.title,
    this.duration,
  });

  final String url;
  final MediaRef thumbnail;
  final String title;
  final String? duration;
}

class MangaReplySummary {
  const MangaReplySummary({
    required this.id,
    required this.author,
    required this.text,
    this.createdAt,
    this.avatarAsset,
    this.isDemo = false,
  });
  final String id, author, text;
  final DateTime? createdAt;
  final String? avatarAsset;
  final bool isDemo;
}

/// Shared sample threads; not server posts or persisted user replies.
List<MangaReplySummary> demoCommentReplies(String parentId, String author) {
  final texts = switch (author) {
    'Саруул' => [
      'Санал нэг байна. Эхлэл нь шууд сонирхол татлаа.',
      'Дараагийн бүлгийг хамтдаа хүлээе!',
    ],
    'Номин' => [
      'Өнгө, жижиг деталиуд нь үнэхээр гоё.',
      'Энэ хэсгийн зураглал надад ч таалагдсан.',
    ],
    'Ану' => ['Дараагийн бүлэгт харилцаа нь илүү тодрох байх.'],
    _ => const <String>[],
  };
  return [
    for (final entry in texts.indexed)
      MangaReplySummary(
        id: '$parentId:sample:${entry.$1}',
        author: entry.$1 == 0 ? 'Тэмүүлэн' : 'Энхжин',
        avatarAsset: entry.$1 == 0
            ? 'assets/images/cover_golden_crown.png'
            : null,
        text: entry.$2,
        createdAt: DateTime(2026, 9, 22, 10, entry.$1 * 15),
        isDemo: true,
      ),
  ];
}

class MangaCommentSummary {
  const MangaCommentSummary({
    required this.author,
    required this.text,
    required this.createdAt,
    this.likes = 0,
    this.dislikes = 0,
    this.replies = 0,
    this.best = false,
    this.chapterLabel,
    this.replyItems = const [],
  });

  final String author, text;
  final DateTime createdAt;
  final int likes, dislikes, replies;
  final bool best;
  final String? chapterLabel;
  final List<MangaReplySummary> replyItems;
}

class MangaDetailData {
  const MangaDetailData({
    required this.id,
    required this.title,
    this.cover,
    this.heroBackground,
    this.heroForeground,
    this.detailThemeOverride,
    this.description,
    this.summaryLead,
    this.informationKeywords = const [],
    this.status,
    this.author,
    this.artist,
    this.translator,
    this.editor,
    this.typesetter,
    this.publisher,
    this.uploadedBy,
    this.releaseSchedule,
    this.accessLabel,
    this.genres = const [],
    this.ranking,
    this.views,
    this.nextRelease,
    this.featuredVideo,
    this.chapters = const [],
    this.videos = const [],
    this.comments = const [],
    this.chatEnabled = true,
    this.adult = false,
  });
  final String id, title;
  final bool chatEnabled;

  /// 18+ titles only reach readers the server knows are adults.
  final bool adult;
  final MediaRef? cover;
  final MediaRef? heroBackground, heroForeground;
  final DetailThemeOverride? detailThemeOverride;
  final String? description, status, ranking, views;
  final String? summaryLead;
  final String? author, artist, translator, editor, typesetter;
  final String? publisher, uploadedBy;
  final String? releaseSchedule, accessLabel;
  final List<String> genres;
  final List<String> informationKeywords;
  final DateTime? nextRelease;
  final ExternalVideoPreview? featuredVideo;
  final List<ChapterSummary> chapters;
  final List<MediaRef> videos;
  final List<MangaCommentSummary> comments;
}

class ReelItem {
  const ReelItem({
    required this.id,
    required this.video,
    required this.mangaId,
    this.caption,
    this.chapterId,
  });
  final String id, mangaId;
  final MediaRef video;
  final String? caption, chapterId;
}

class DownloadTask {
  const DownloadTask({
    required this.mangaId,
    required this.chapterId,
    required this.status,
    this.progress,
    this.bytes,
    this.error,
  });
  final String mangaId, chapterId;
  final DownloadStatus status;
  final double? progress;
  final int? bytes;
  final String? error;
}

/// Only supplied, licensed content belongs here. No sample manga ships in the app.
abstract interface class CatalogRepository {
  HomeFeedData get home;
  List<String> get featuredIds;
  List<MangaDetailData> get manga;
  List<ReelItem> get reels;
  MangaDetailData? find(String id);
}

class LocalCatalog implements CatalogRepository {
  const LocalCatalog({
    this.manga = const [],
    this.reels = const [],
    this.home = homePreviewFeed,
    this.featuredIds = const [],
  });
  @override
  final HomeFeedData home;
  @override
  final List<String> featuredIds;
  @override
  final List<MangaDetailData> manga;
  @override
  final List<ReelItem> reels;
  @override
  MangaDetailData? find(String id) {
    for (final item in manga) {
      if (item.id == id) return item;
    }
    return null;
  }
}

final catalogProvider = Provider<CatalogRepository>(
  (ref) => const LocalCatalog(),
);
