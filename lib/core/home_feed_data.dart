import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'comments/comment_date_label.dart';

enum HomeSection {
  continueReading,
  newReleases,
  readerNotes,
  latestChapters,
  recommendations,
  completed,
}

enum FeedState { ready, loading, error }

enum MangaStatus { ongoing, completed, hiatus, incomplete }

@immutable
class MangaPreview {
  const MangaPreview({
    required this.id,
    required this.title,
    this.posterAssetPath,
    this.status,
    this.statusName,
    this.statusColor,
    this.chapterLabel,
    this.chapterId,
    this.publishedTimeLabel,
  });
  final String id, title;
  final String? posterAssetPath, chapterLabel, chapterId, publishedTimeLabel;
  final MangaStatus? status;
  final String? statusName;
  final Color? statusColor;
}

@immutable
class ReaderNote {
  const ReaderNote({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.comment,
    required this.mangaId,
    required this.mangaTitle,
    this.avatarAssetPath,
    this.mangaCoverAssetPath,
    this.publishedTimeLabel,
    this.createdAt,
    this.chapterId,
  });
  final String id, userId, displayName, comment, mangaId, mangaTitle;
  final String? avatarAssetPath,
      mangaCoverAssetPath,
      chapterId,
      publishedTimeLabel;
  final DateTime? createdAt;

  String? get timeLabel => createdAt == null
      ? publishedTimeLabel
      : commentDateLabel(createdAt!, DateTime.now());
}

@immutable
class ContinueReadingItem {
  const ContinueReadingItem({
    required this.mangaId,
    required this.title,
    required this.progress,
    this.posterAssetPath,
    this.chapterId,
    this.chapterLabel,
  });

  final String mangaId, title;
  final String? posterAssetPath, chapterId, chapterLabel;
  final double progress;
}

class HomeDisplay {
  const HomeDisplay({
    required this.hiddenSections,
    required this.continueReading,
    required this.readerNotes,
    this.topPicks = const [],
    this.manhwaRanks = const [],
    this.announcement,
  });

  final Set<String> hiddenSections;
  final bool continueReading, readerNotes;
  final List<MangaPreview> topPicks;

  /// The Rank tab's top three, in order.
  final List<MangaPreview> manhwaRanks;
  final ({String seriesId, String text})? announcement;
}

@immutable
class HomeFeedData {
  const HomeFeedData({
    this.newReleases = const [],
    this.continueReading = const [],
    this.readerNotes = const [],
    this.latestChapters = const [],
    this.recommendations = const [],
    this.completed = const [],
    this.state = FeedState.ready,
    this.notesState = FeedState.ready,
    this.previewPlaceholders = false,
    this.display,
  });
  final List<MangaPreview> newReleases,
      latestChapters,
      recommendations,
      completed;
  final List<ContinueReadingItem> continueReading;
  final List<ReaderNote> readerNotes;
  final FeedState state, notesState;
  final bool previewPlaceholders;
  final HomeDisplay? display;

  HomeFeedData copyWith({
    List<ContinueReadingItem>? continueReading,
    List<ReaderNote>? readerNotes,
    FeedState? state,
    FeedState? notesState,
  }) => HomeFeedData(
    newReleases: newReleases,
    continueReading: continueReading ?? this.continueReading,
    readerNotes: readerNotes ?? this.readerNotes,
    latestChapters: latestChapters,
    recommendations: recommendations,
    completed: completed,
    state: state ?? this.state,
    notesState: notesState ?? this.notesState,
    previewPlaceholders: previewPlaceholders,
    display: display,
  );
}

// Empty shapes demonstrate layout without inventing manga/user/review content.
const homePreviewFeed = HomeFeedData(previewPlaceholders: true);
