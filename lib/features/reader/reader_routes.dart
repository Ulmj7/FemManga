import '../../core/theme/manga_detail_theme.dart';
import '../../core/catalog.dart';

abstract final class ReaderRoutes {
  static const pattern = '/reader/:manga/:chapter';
  static const numberPattern = '/reader/:manga/number/:number';
  static String byNumber(String seriesId, num episodeNo) =>
      '/reader/${Uri.encodeComponent(seriesId)}/number/${chapterNumberLabel(episodeNo)}';

  static String location(
    String mangaId,
    String chapterId, {
    bool? start,
    bool offline = false,
    String? returnTo,
  }) {
    final query = [
      if (start != null) 'start=$start',
      'offline=$offline',
      if (returnTo != null) 'returnTo=${Uri.encodeQueryComponent(returnTo)}',
    ];
    return '/reader/${Uri.encodeComponent(mangaId)}/${Uri.encodeComponent(chapterId)}?${query.join('&')}';
  }
}

class ReaderHandoff {
  const ReaderHandoff({
    required this.pageId,
    required this.pageIndex,
    required this.relativeOffset,
    required this.palette,
    this.initialScrollOffset,
    this.sourceCanvasWidth,
    this.viewportOffset = 0,
    this.scrollVelocity = 0,
    this.restoreInitialPosition = true,
    this.onReturnToDetail,
    this.onReturnToDetailCancelled,
  });

  final String pageId;
  final int pageIndex;
  final double relativeOffset;
  final MangaDetailPalette palette;
  final double? initialScrollOffset;
  final double? sourceCanvasWidth;

  /// Position of the checkpoint within the SafeArea's reading viewport.
  final double viewportOffset;
  final double scrollVelocity;
  final bool restoreInitialPosition;
  final Future<bool> Function(ReaderReturnAnchor anchor)? onReturnToDetail;
  final void Function(ReaderReturnAnchor anchor)? onReturnToDetailCancelled;

  ReaderHandoff withReturnHandler(
    Future<bool> Function(ReaderReturnAnchor anchor) handler, {
    void Function(ReaderReturnAnchor anchor)? onCancelled,
  }) => ReaderHandoff(
    pageId: pageId,
    pageIndex: pageIndex,
    relativeOffset: relativeOffset,
    palette: palette,
    initialScrollOffset: initialScrollOffset,
    sourceCanvasWidth: sourceCanvasWidth,
    viewportOffset: viewportOffset,
    scrollVelocity: scrollVelocity,
    restoreInitialPosition: restoreInitialPosition,
    onReturnToDetail: handler,
    onReturnToDetailCancelled: onCancelled,
  );

  /// Chapter replacements retain the live Detail destination, not the old anchor.
  ReaderHandoff forChapterChange() => ReaderHandoff(
    pageId: '',
    pageIndex: 0,
    relativeOffset: 0,
    palette: palette,
    restoreInitialPosition: false,
    onReturnToDetail: onReturnToDetail,
    onReturnToDetailCancelled: onReturnToDetailCancelled,
  );
}

/// Position of the actual chapter artwork, excluding Reader's synthetic cover.
class ReaderReturnAnchor {
  const ReaderReturnAnchor({
    required this.chapterId,
    required this.pageId,
    required this.viewportOffset,
    required this.scrollVelocity,
  });
  final String chapterId, pageId;
  final double viewportOffset, scrollVelocity;
}
