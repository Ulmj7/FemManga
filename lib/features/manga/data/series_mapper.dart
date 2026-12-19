import 'dart:ui';

import '../../../core/catalog.dart';
import '../../../core/home_feed_data.dart' as feed;
import '../domain/catalog_options.dart';
import '../domain/manga.dart';

Map<String, dynamic> catalogObject(Object? value) {
  if (value is! Map) throw const FormatException('Expected catalog object');
  return Map<String, dynamic>.from(value);
}

List<Map<String, dynamic>> catalogArray(Object? value) {
  if (value is! List) throw const FormatException('Expected catalog array');
  return value.map(catalogObject).toList();
}

String requiredText(Map<String, dynamic> json, String key) {
  final value = optionalText(json[key]);
  if (value == null) throw const FormatException('Missing catalog field');
  return value;
}

String? optionalText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

int number(Object? value, [int fallback = 0]) =>
    value is num && value.isFinite ? value.toInt() : fallback;

Color? catalogColor(Object? value) {
  if (value is! String || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value)) {
    return null;
  }
  return Color(0xff000000 | int.parse(value.substring(1), radix: 16));
}

SeriesStatus parseSeriesStatus(Object? value) {
  final json = catalogObject(value);
  return SeriesStatus(
    id: requiredText(json, 'id'),
    name: requiredText(json, 'name'),
    color: optionalText(json['color']) ?? '#777777',
    sortOrder: number(json['sortOrder']),
    isDefault: json['isDefault'] == true,
    isCompleted: json['isCompleted'] == true,
  );
}

class ApiSeries {
  ApiSeries(Object? value) : json = catalogObject(value) {
    id = requiredText(json, 'id');
    title = requiredText(json, 'title');
  }
  final Map<String, dynamic> json;
  late final String id, title;

  SeriesStatus? get status =>
      json['status'] is Map ? parseSeriesStatus(json['status']) : null;
  List<CatalogGenre> get genres => [
    for (final row
        in json['genres'] is List ? json['genres'] as List : const [])
      if (row is Map)
        _genre(
          row['genre'] is Map
              ? catalogObject(row['genre'])
              : catalogObject(row),
        ),
  ];

  static CatalogGenre _genre(Map<String, dynamic> json) => CatalogGenre(
    id: requiredText(json, 'id'),
    slug: requiredText(json, 'slug'),
    name: requiredText(json, 'name'),
  );

  String? _image(Object? value) {
    final text = optionalText(value);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    return uri != null &&
            const {'https', 'http'}.contains(uri.scheme) &&
            uri.host.isNotEmpty
        ? text
        : null;
  }

  Map<String, dynamic>? get _artwork =>
      json['heroArtwork'] is Map ? catalogObject(json['heroArtwork']) : null;

  String? _artworkImage(String key) {
    final source = _artwork?[key];
    if (source is! Map) return null;
    final variants = [
      for (final variant
          in source['variants'] is List ? source['variants'] as List : const [])
        if (variant is Map && _image(variant['url']) != null)
          catalogObject(variant),
    ]..sort((a, b) => number(a['width']).compareTo(number(b['width'])));
    final candidates = variants.where((v) => number(v['width']) >= 1200);
    return _image((candidates.firstOrNull ?? variants.lastOrNull)?['url']) ??
        _image(source['sourceUrl']);
  }

  String get cover => _image(json['thumbnail']) ?? '';
  String? get background =>
      _artworkImage('background') ??
      _image(json['banner']) ??
      _image(json['thumbnail']);
  String? get character {
    final mode = _artwork?['mode'] ?? json['heroImageMode'];
    return mode == 'CHARACTER'
        ? _artworkImage('character') ?? _image(json['characterImageUrl'])
        : null;
  }

  MangaStatus get legacyStatus => status?.isCompleted == true
      ? MangaStatus.completed
      : status?.id == 'hiatus'
      ? MangaStatus.hiatus
      : status?.isDefault == true
      ? MangaStatus.ongoing
      : MangaStatus.incomplete;

  Manga get manga => Manga(
    id: id,
    title: title,
    subtitle: optionalText(json['author']) ?? '',
    coverPath: cover,
    status: legacyStatus,
    genres: {
      for (final option in genres)
        for (final genre in MangaGenre.values)
          if (genre.name == option.slug) genre,
    },
    catalogGenres: genres,
    serverStatus: status,
    // List rows embed only the latest episode, so only `_count` is a real total.
    chapterCount: json['_count'] is Map
        ? number((json['_count'] as Map)['episodes'])
        : 0,
    rating: 0,
    heroBackgroundPath: background,
    heroForegroundPath: character,
    description: optionalText(json['description']),
    author: optionalText(json['author']),
    translator: optionalText(json['translator']),
    editor: optionalText(json['editor']),
    typesetter: optionalText(json['typesetter']),
    views: json['views'] is num ? json['views'].toString() : null,
    followers: number(json['followers']),
    isAdult: json['isAdult'] == true,
    chatEnabled: json['chatEnabled'] != false,
  );

  MangaDetailData detail({List<ChapterSummary> chapters = const []}) {
    final palette = _artwork?['palette'];
    final colors = palette is Map ? palette : const <String, dynamic>{};
    final backgroundColor = catalogColor(colors['background']);
    final accent = catalogColor(colors['accent']);
    MediaRef? media(String? path) =>
        path == null || path.isEmpty ? null : MediaRef(path, asset: false);
    return MangaDetailData(
      id: id,
      title: title,
      cover: media(cover),
      heroBackground: media(background),
      heroForeground: media(character),
      detailThemeOverride: backgroundColor != null && accent != null
          ? DetailThemeOverride(
              background: backgroundColor,
              accent: accent,
              surface: catalogColor(colors['surface']),
              foreground:
                  catalogColor(colors['foreground']) ?? const Color(0xfff8fafc),
            )
          : null,
      description: optionalText(json['description']),
      status: status?.name,
      genres: genres.map((g) => g.name).toList(),
      author: optionalText(json['author']),
      editor: optionalText(json['editor']),
      translator: optionalText(json['translator']),
      typesetter: optionalText(json['typesetter']),
      views: json['views'] is num ? json['views'].toString() : null,
      chatEnabled: json['chatEnabled'] != false,
      adult: json['isAdult'] == true,
      chapters: chapters,
    );
  }

  feed.MangaPreview preview({Map<String, dynamic>? episode}) {
    final chapterNumber = episode == null
        ? null
        : episodeNumber(episode['number']);
    return feed.MangaPreview(
      id: id,
      title: title,
      posterAssetPath: cover.isEmpty ? null : cover,
      status: status == null
          ? null
          : switch (legacyStatus) {
              MangaStatus.completed => feed.MangaStatus.completed,
              MangaStatus.ongoing => feed.MangaStatus.ongoing,
              MangaStatus.hiatus => feed.MangaStatus.hiatus,
              MangaStatus.incomplete => feed.MangaStatus.incomplete,
            },
      statusName: status?.name,
      statusColor: catalogColor(status?.color),
      chapterId: episode == null ? null : requiredText(episode, 'id'),
      chapterLabel: chapterNumber == null
          ? null
          : 'Бүлэг ${chapterNumberLabel(chapterNumber)}',
    );
  }
}

num episodeNumber(Object? value) {
  if (value is! num || !value.isFinite || value < 0) {
    throw const FormatException('Invalid episode number');
  }
  return value;
}

ChapterSummary parseEpisode(
  Map<String, dynamic> json, {
  bool withPages = false,
}) {
  final id = requiredText(json, 'id');
  final denied = json['hasAccess'] == false || json['isLocked'] == true;
  // Restricted responses may omit pages entirely. Access metadata must win
  // before parsing any artwork, including malformed or stale page records.
  final pages = withPages && !denied
      ? catalogArray(json['pages'])
      : <Map<String, dynamic>>[];
  pages.sort(
    (a, b) => number(a['pageNumber']).compareTo(number(b['pageNumber'])),
  );
  final parsedPages = <ChapterPage>[];
  for (final page in pages) {
    final variants = [
      for (final variant
          in page['readerVariants'] is List
              ? page['readerVariants'] as List
              : const [])
        if (variant is Map &&
            optionalText(variant['url']) != null &&
            number(variant['width']) > 0 &&
            number(variant['height']) > 0)
          catalogObject(variant),
    ]..sort((a, b) => number(a['width']).compareTo(number(b['width'])));
    final selected =
        variants.where((v) => number(v['width']) >= 1440).firstOrNull ??
        variants.lastOrNull;
    final url =
        optionalText(page['readerImageUrl']) ??
        optionalText(selected?['url']) ??
        optionalText(page['optimizedImageUrl']) ??
        requiredText(page, 'imageUrl');
    final uri = Uri.tryParse(url);
    final width = number(page['width']), height = number(page['height']);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        width <= 0 ||
        height <= 0) {
      throw const FormatException('Invalid reader page');
    }
    parsedPages.add(
      ChapterPage(
        requiredText(page, 'id'),
        MediaRef(url, asset: false),
        aspectRatio: width / height,
      ),
    );
  }
  return ChapterSummary(
    id: id,
    number: episodeNumber(json['number']),
    title: optionalText(json['title']),
    // Summaries never grant access. Opening one asks the episode endpoint;
    // only the pages returned by that endpoint are rendered.
    requiresAccessCheck: !withPages && !denied,
    access: withPages && !denied ? ChapterAccess.free : ChapterAccess.locked,
    pages: parsedPages,
    thumbnail: optionalText(json['thumbnail']) == null
        ? null
        : MediaRef(json['thumbnail'] as String, asset: false),
    publishedAt: DateTime.tryParse(optionalText(json['publishedAt']) ?? ''),
    likes: json['likeCount'] is num ? number(json['likeCount']) : null,
    hasLiked: json['hasLiked'] == true,
    readerRevision: optionalText(json['readerRevision']),
    readerContextComplete: json['readerContextComplete'] == true,
  );
}
