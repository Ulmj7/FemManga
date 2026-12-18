import 'catalog_options.dart';

enum MangaStatus { completed, incomplete, ongoing, hiatus }

enum MangaGenre {
  fantasy,
  romance,
  action,
  drama,
  adventure,
  mystery,
  historical,
  comedy,
  school,
}

class MangaFeaturedVideo {
  const MangaFeaturedVideo({
    required this.url,
    required this.thumbnailPath,
    required this.title,
    this.duration,
  });

  final String url;
  final String thumbnailPath;
  final String title;
  final String? duration;
}

class Manga {
  const Manga({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.coverPath,
    required this.status,
    required this.genres,
    required this.chapterCount,
    required this.rating,
    this.isNew = false,
    this.heroBackgroundPath,
    this.heroForegroundPath,
    this.description,
    this.summaryLead,
    this.informationKeywords = const [],
    this.author,
    this.artist,
    this.translator,
    this.editor,
    this.typesetter,
    this.publisher,
    this.uploadedBy,
    this.releaseSchedule,
    this.accessLabel,
    this.views,
    this.featuredVideo,
    this.nextRelease,
    this.catalogGenres = const [],
    this.serverStatus,
    this.followers = 0,
    this.isAdult = false,
    this.chatEnabled = true,
  });

  final List<CatalogGenre> catalogGenres;
  final SeriesStatus? serverStatus;
  final int followers;
  final bool isAdult, chatEnabled;
  final String id;
  final String title;
  final String subtitle;
  final String coverPath;
  final MangaStatus status;
  final Set<MangaGenre> genres;
  final int chapterCount;
  final double rating;
  final bool isNew;
  final String? heroBackgroundPath;
  final String? heroForegroundPath;
  final String? description;
  final String? summaryLead;
  final List<String> informationKeywords;
  final String? author;
  final String? artist;
  final String? translator;
  final String? editor;
  final String? typesetter;
  final String? publisher;
  final String? uploadedBy;
  final String? releaseSchedule;
  final String? accessLabel;
  final String? views;
  final MangaFeaturedVideo? featuredVideo;
  final DateTime? nextRelease;
}
