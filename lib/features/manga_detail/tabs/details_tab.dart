import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/catalog.dart';
import '../../../core/catalog_loader.dart';
import '../../../core/local_state.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets.dart';
import '../../../core/reader/reader_scroll_controller.dart';
import '../../reader/reader_routes.dart';
import '../../../core/theme/manga_detail_theme.dart';
import '../widgets/featured_video_card.dart';
import '../widgets/inline_chapter_reader.dart';
import '../../chat/chat_navigation.dart';

/// "Үргэлжлүүлэх" tab: summary, continue-reading, featured video.
class DetailsTab extends ConsumerStatefulWidget {
  const DetailsTab({
    super.key,
    required this.manga,
    required this.palette,
    required this.store,
    required this.scrollController,
    this.remoteCheckpoint,
    this.onHeaderVisibilityChanged,
    this.headerVisibility,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;
  final LocalState store;

  /// The account's position from another device, used when this one has none.
  final ReadingCheckpoint? remoteCheckpoint;
  final ScrollController scrollController;
  final ValueChanged<double>? onHeaderVisibilityChanged;

  /// How visible the pinned bar is while the preview takes over the screen.
  final ValueListenable<double>? headerVisibility;

  @override
  ConsumerState<DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends ConsumerState<DetailsTab> {
  bool _scrollReturning = false;
  bool _preparedScrollReturn = false;
  ReaderReturnAnchor? _returnAnchor;
  Completer<bool>? _returnLayout;
  double? _returnVelocity;
  bool expanded = false;
  bool _resolved = false;
  ReadingCheckpoint? _previewCheckpoint;
  int _previewVersion = 0;
  bool _readerPending = false, _returnScheduled = false;
  final _pendingEpisodeLikes = <String>{};
  GoRouter? _router;
  ValueKey<String>? _detailPageKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (_router != router) {
      _router?.routerDelegate.removeListener(_schedulePreviewRefresh);
      _router = router;
      _router?.routerDelegate.addListener(_schedulePreviewRefresh);
    }
    _detailPageKey = router == null ? null : GoRouterState.of(context).pageKey;
    _schedulePreviewRefresh();
  }

  bool get _detailIsCurrent {
    if (ModalRoute.isCurrentOf(context) == false) return false;
    final router = _router;
    return router == null ||
        (router.routerDelegate.currentConfiguration.isNotEmpty &&
            router.state.pageKey == _detailPageKey);
  }

  void _schedulePreviewRefresh() {
    if (mounted && _detailIsCurrent && _preparedScrollReturn) {
      _preparedScrollReturn = false;
      _readerPending = false;
    }
    if (mounted && _detailIsCurrent && _returnVelocity != null) {
      final velocity = _returnVelocity!;
      _returnVelocity = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final scroll = widget.scrollController;
        if (mounted &&
            _detailIsCurrent &&
            scroll is ReaderScrollController &&
            !scroll.dragging) {
          scroll.resumeFling(velocity);
        }
      });
    }
    if (_scrollReturning) return;
    if (!mounted || !_readerPending || _returnScheduled || !_detailIsCurrent) {
      return;
    }
    // Detail lives in a tab navigator while Reader uses the root navigator.
    // Its own ModalRoute can stay current beneath Reader, so wait for the
    // router's top page too, including after Reader chapter replacements.
    _returnScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returnScheduled = false;
      if (mounted && _readerPending && _detailIsCurrent) _refreshPreview();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    final pending = _returnLayout;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    _router?.routerDelegate.removeListener(_schedulePreviewRefresh);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DetailsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.manga.id != widget.manga.id) {
      _resolved = false;
      _readerPending = false;
      expanded = false;
      _previewVersion++;
    } else {
      final oldRemote = oldWidget.remoteCheckpoint;
      final remote = widget.remoteCheckpoint;
      final remoteChanged =
          oldRemote?.chapterId != remote?.chapterId ||
          oldRemote?.progress != remote?.progress ||
          oldRemote?.updatedAt != remote?.updatedAt;
      if (remoteChanged &&
          !_readerPending &&
          widget.store.latest(widget.manga.id) == null) {
        // History can arrive after the series. Adopt it once while this device
        // has not begun reading, without moving an active inline reader.
        _resolved = false;
        _previewVersion++;
      }
    }
  }

  Future<void> _openChapter(
    ChapterSummary chapter, {
    ReaderHandoff? handoff,
    bool start = false,
  }) async {
    if (!mounted || _readerPending || !_detailIsCurrent) return;
    _readerPending = true;
    final account = readCurrentUserId(ref);
    final routedHandoff = handoff?.withReturnHandler((anchor) {
      if (!mounted || readCurrentUserId(ref) != account) {
        return Future.value(false);
      }
      return _prepareScrollReturn(anchor);
    }, onCancelled: _cancelScrollReturn);
    await context.push<void>(
      ReaderRoutes.location(
        widget.manga.id,
        chapter.id,
        start: start ? true : null,
        returnTo: GoRouterState.of(context).uri.toString(),
      ),
      extra: routedHandoff,
    );
    if (mounted) _schedulePreviewRefresh();
  }

  Future<bool> _prepareScrollReturn(ReaderReturnAnchor anchor) async {
    if (!mounted || !_readerPending || _scrollReturning) return false;
    final data =
        ref.read(catalogLoaderProvider)?.cachedDetail(widget.manga.id) ??
        widget.manga;
    final chapter = data.chapters
        .where((item) => item.id == anchor.chapterId)
        .firstOrNull;
    if (chapter == null ||
        !chapter.readable ||
        !_hasPreviewPages(chapter) ||
        chapter.pages.first.id != anchor.pageId) {
      return false;
    }
    final previous = _previewCheckpoint;
    final completion = Completer<bool>();
    _returnLayout = completion;
    _scrollReturning = true;
    _preparedScrollReturn = false;
    _returnVelocity = null;
    setState(() {
      _returnAnchor = anchor;
      _previewCheckpoint = ReadingCheckpoint(
        mangaId: widget.manga.id,
        chapterId: anchor.chapterId,
        pageId: anchor.pageId,
        pageIndex: 0,
        relativeOffset: 0,
        updatedAt: DateTime.now(),
        progress: 0,
      );
      _resolved = true;
      _previewVersion++;
    });
    // Prepare the retained Detail route before exposing it. This is layout work,
    // not a timer: unloaded/invalid geometry must never pop Reader to a blank view.
    for (
      var frame = 0;
      frame < 6 && mounted && !completion.isCompleted;
      frame++
    ) {
      WidgetsBinding.instance.ensureVisualUpdate();
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return false;
    final ready = completion.isCompleted && await completion.future;
    _returnLayout = null;
    _scrollReturning = false;
    if (ready) {
      // Commit only once the root Reader route is actually gone. A new gesture
      // or modal during preparation must not strand the retained Detail route.
      _preparedScrollReturn = true;
      _returnVelocity = anchor.scrollVelocity;
    } else {
      setState(() {
        _returnAnchor = null;
        _previewCheckpoint = previous;
        _previewVersion++;
      });
      _schedulePreviewRefresh();
    }
    return ready;
  }

  void _returnArtworkReady() {
    final pending = _returnLayout;
    if (pending != null && !pending.isCompleted) {
      widget.onHeaderVisibilityChanged?.call(1);
      pending.complete(true);
    }
  }

  void _cancelScrollReturn(ReaderReturnAnchor anchor) {
    if (!mounted || !identical(_returnAnchor, anchor)) return;
    _preparedScrollReturn = false;
    _returnVelocity = null;
    _returnAnchor = null;
    _schedulePreviewRefresh();
  }

  void _refreshPreview() {
    _readerPending = false;
    _preparedScrollReturn = false;
    _returnAnchor = null;
    _returnVelocity = null;
    widget.onHeaderVisibilityChanged?.call(1);
    // Back returns to the manga overview. Keeping the old artwork at the top
    // makes Detail look like Reader and can carry a scroll activity into it.
    // The preview still resumes from the saved checkpoint on the next visit.
    final scroll = widget.scrollController;
    if (scroll.hasClients) {
      if (scroll is ReaderScrollController) scroll.freeze();
      scroll.jumpTo(scroll.position.minScrollExtent);
    }
    setState(() {
      _resolved = false;
      _previewVersion++;
    });
  }

  bool _likeChapter(ChapterSummary chapter) {
    final loader = ref.read(catalogLoaderProvider);
    if (loader == null ||
        chapter.hasLiked ||
        !_pendingEpisodeLikes.add(chapter.id)) {
      return false;
    }
    final seriesId = widget.manga.id;
    unawaited(() async {
      try {
        await loader.setEpisodeLiked(seriesId, chapter.id, true);
      } catch (error) {
        if (mounted && widget.manga.id == seriesId) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(ApiFailure.from(error).message)),
          );
        }
      } finally {
        _pendingEpisodeLikes.remove(chapter.id);
      }
    }());
    return true;
  }

  /// The pinned bar fades out as the chapter preview reaches the top of the
  /// screen. Text above the preview has scrolled under the bar by then and
  /// would show through it, so it fades out first.
  Widget _fadeWithHeader(Widget child) {
    final visibility = widget.headerVisibility;
    if (visibility == null) return child;
    return ValueListenableBuilder<double>(
      valueListenable: visibility,
      child: child,
      builder: (context, value, child) {
        final opacity = ((value - .85) / .15).clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: opacity == 0,
          child: Opacity(opacity: opacity, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final manga = widget.manga;
    final palette = widget.palette;
    final ordered = [...manga.chapters]
      ..sort((a, b) => a.number.compareTo(b.number));
    if (!_resolved) {
      _previewCheckpoint =
          widget.store.latest(manga.id) ?? widget.remoteCheckpoint;
      _resolved = true;
    }
    final latest = _previewCheckpoint;
    final checkpointChapter = latest == null
        ? null
        : ordered
              .where((chapter) => chapter.id == latest.chapterId)
              .firstOrNull;
    final completed = checkpointChapter != null && latest!.progress >= 1;
    final checkpointIndex = checkpointChapter == null
        ? -1
        : ordered.indexWhere((chapter) => chapter.id == checkpointChapter.id);
    // Keep the final chapter available to reread from its first page.
    final advanceToNext = completed && checkpointIndex < ordered.length - 1;
    final candidate = advanceToNext
        ? ordered[checkpointIndex + 1]
        : checkpointChapter ?? ordered.firstOrNull;
    final loader = ref.watch(catalogLoaderProvider);
    AsyncValue<MangaDetailData>? episode;
    if (candidate != null &&
        candidate.readable &&
        !_hasPreviewPages(candidate) &&
        loader != null) {
      // The series response lists episodes without their page payloads.
      // Load the chosen continuation just as Reader does, without treating an
      // uncached online chapter as locked or silently returning to chapter one.
      episode = ref.watch(
        remoteEpisodeProvider((seriesId: manga.id, episodeId: candidate.id)),
      );
    }
    final selected =
        episode?.asData?.value.chapters
            .where((chapter) => chapter.id == candidate?.id)
            .firstOrNull ??
        candidate;
    final selectedIndex = selected == null
        ? -1
        : ordered.indexWhere((chapter) => chapter.id == selected.id);
    final next = selectedIndex >= 0 && selectedIndex < ordered.length - 1
        ? ordered[selectedIndex + 1]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _fadeWithHeader(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            key: const ValueKey('continue-summary'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (manga.accessLabel case final access?
                        when access != 'Үнэгүй бүлгүүд боломжтой')
                      _SummaryBadge(
                        text: access,
                        color: palette.textOn(palette.background, opacity: .92),
                        foreground: palette.background,
                      ),
                  ],
                ),
                if (manga.accessLabel != null &&
                    manga.accessLabel != 'Үнэгүй бүлгүүд боломжтой')
                  const SizedBox(height: 10),
                AnimatedSize(
                  duration: motion(context, 220),
                  curve: Curves.easeOutCubic,
                  child: Text(
                    manga.description?.trim().isNotEmpty == true
                        ? manga.description!
                        : 'Мэдээлэл оруулаагүй.',
                    maxLines: expanded ? null : 3,
                    overflow: expanded ? null : TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textOn(palette.background, opacity: .82),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.center,
                  child: IconButton(
                    tooltip: expanded ? 'Хураах' : 'Дэлгэрүүлэх',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => expanded = !expanded),
                    icon: AnimatedRotation(
                      turns: expanded ? .5 : 0,
                      duration: motion(context, 180),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: palette.foreground,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                if (manga.featuredVideo case final video?) ...[
                  const SizedBox(height: 4),
                  FeaturedVideoCard(video: video, palette: palette),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (latest != null && checkpointChapter == null)
          _fadeWithHeader(
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'Хадгалсан бүлэг олдсонгүй. Эхний бүлгийг харууллаа.',
                style: TextStyle(
                  color: palette.textOn(palette.background, opacity: .65),
                  fontSize: 12,
                ),
              ),
            ),
          ),
        if (episode?.isLoading == true)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            child: Column(
              children: [
                CircularProgressIndicator(color: palette.accent),
                const SizedBox(height: 14),
                Text(
                  'Бүлгийг бэлдэж байна...',
                  style: TextStyle(color: palette.foreground),
                ),
              ],
            ),
          )
        else if (episode?.hasError == true)
          Padding(
            padding: const EdgeInsets.all(20),
            child: EmptyState(
              'Бүлэг ачаалж чадсангүй.',
              ApiFailure.from(episode!.error!).message,
              action: OutlinedButton(
                onPressed: () {
                  if (candidate == null) return;
                  loader!.retryEpisode(manga.id, candidate.id);
                  ref.invalidate(
                    remoteEpisodeProvider((
                      seriesId: manga.id,
                      episodeId: candidate.id,
                    )),
                  );
                },
                child: const Text('Дахин оролдох'),
              ),
            ),
          )
        else if (selected != null &&
            selected.readable &&
            _hasPreviewPages(selected))
          SizedBox(
            child: InlineChapterReader(
              key: ValueKey('${selected.id}:$_previewVersion'),
              manga: manga,
              onDoubleTapLike: () => _likeChapter(selected),
              chapter: selected,
              checkpoint: !completed && selected.id == latest?.chapterId
                  ? latest
                  : null,
              palette: palette,
              scrollController: widget.scrollController,
              store: widget.store,
              onHeaderVisibilityChanged: widget.onHeaderVisibilityChanged,
              returnAnchor: _returnAnchor,
              onReturnRestored: _returnArtworkReady,
              onNext: next == null
                  ? null
                  : () {
                      if (!next.readable) {
                        accessSheet(context);
                        return;
                      }
                      _openChapter(next, start: true);
                    },
              onHandoff: (handoff) async {
                await _openChapter(selected, handoff: handoff);
              },
            ),
          )
        else if (selected != null && selected.requiresAccessCheck)
          Padding(
            padding: const EdgeInsets.all(20),
            child: FilledButton.icon(
              key: const ValueKey('detail-read-online'),
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(
                checkpointChapter == null
                    ? 'Уншиж эхлэх'
                    : 'Бүлэг ${selected.numberLabel} үргэлжлүүлэх',
              ),
              onPressed: () => _openChapter(selected, start: completed),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 20),
            decoration: BoxDecoration(
              color: palette.surface.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: EmptyState(
              selected?.readable == false
                  ? 'Бүлэг түгжээтэй'
                  : 'Унших бүлэг алга',
              selected?.readable == false
                  ? 'Үргэлжлүүлэх бүлгийн эрхийг шалгана уу.'
                  : 'Унших боломжтой зурагтай бүлэг нэмэгдээгүй байна.',
              action: selected?.readable == false
                  ? OutlinedButton(
                      onPressed: () => accessSheet(context),
                      child: const Text('Эрх шалгах'),
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  bool _hasPreviewPages(ChapterSummary chapter) =>
      chapter.pages.isNotEmpty &&
      chapter.pages.every(
        (page) => page.aspectRatio.isFinite && page.aspectRatio > 0,
      );
}

class _SummaryBadge extends StatelessWidget {
  const _SummaryBadge({
    required this.text,
    required this.color,
    required this.foreground,
  });

  final String text;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: foreground,
        fontSize: 10,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}
