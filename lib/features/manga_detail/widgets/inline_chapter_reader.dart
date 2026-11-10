import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';

import '../../../core/catalog.dart';
import '../../../core/local_state.dart';
import '../../../core/reader/reader_canvas.dart';
import '../../../core/reader/reader_scroll_controller.dart';
import '../../reader/reader_routes.dart';
import '../../../core/theme/manga_detail_theme.dart';

class InlineChapterReader extends StatefulWidget {
  const InlineChapterReader({
    super.key,
    required this.manga,
    required this.chapter,
    required this.checkpoint,
    required this.palette,
    required this.scrollController,
    required this.store,
    required this.onNext,
    required this.onHandoff,
    this.onHeaderVisibilityChanged,
    this.onDoubleTapLike,
    this.returnAnchor,
    this.onReturnRestored,
  });

  final MangaDetailData manga;
  final bool Function()? onDoubleTapLike;
  final ChapterSummary chapter;
  final ReadingCheckpoint? checkpoint;
  final MangaDetailPalette palette;
  final ScrollController scrollController;
  final LocalState store;
  final VoidCallback? onNext;
  final Future<void> Function(ReaderHandoff handoff) onHandoff;
  final ValueChanged<double>? onHeaderVisibilityChanged;
  final ReaderReturnAnchor? returnAnchor;
  final VoidCallback? onReturnRestored;

  @override
  State<InlineChapterReader> createState() => _InlineChapterReaderState();
}

class _InlineChapterReaderState extends State<InlineChapterReader> {
  final _readerKey = GlobalKey();
  final _transitionKey = GlobalKey();
  final _pageKeys = <String, GlobalKey>{};
  Timer? _saveDebounce;
  ScrollPosition? _observedPosition;
  bool _handedOff = false, _handoffScheduled = false, _handoffArmed = false;
  late int _resumeIndex;
  late double _resumeFraction;
  double? _lastOffset;
  bool _geometryScheduled = false;
  double _canvasInset = 16, _canvasWidth = 0;
  ReadingCheckpoint? _widthAnchor;
  bool _downwardIntent = false, _needsUpwardRearm = false;
  bool _returnRestorePending = false, _returnRestoreScheduled = false;
  final _readyPages = <String>{};
  final _pointers = <int>{};

  GlobalKey _pageKey(int index) =>
      _pageKeys.putIfAbsent(widget.chapter.pages[index].id, GlobalKey.new);

  void _scheduleHeaderVisibility() {
    if (_returnRestorePending) {
      _scheduleReturnRestore();
      return;
    }
    if (_geometryScheduled || !mounted) return;
    _geometryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _geometryScheduled = false;
      if (!mounted || _handedOff || ModalRoute.isCurrentOf(context) == false) {
        return;
      }
      final box = _transitionKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      const distance = 160.0;
      final progress =
          ((box.localToGlobal(Offset.zero).dy -
                      MediaQuery.paddingOf(context).top) /
                  distance)
              .clamp(0.0, 1.0);
      if (_needsUpwardRearm &&
          !_downwardIntent &&
          box.localToGlobal(Offset.zero).dy >
              MediaQuery.paddingOf(context).top + 48) {
        _needsUpwardRearm = false;
      }
      widget.onHeaderVisibilityChanged?.call(
        _handoffArmed ? Curves.easeInOut.transform(progress) : 1,
      );
      final reduced =
          MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context);
      final rawInset = reduced
          ? 0.0
          : 16.0 * Curves.easeInOut.transform(progress);
      final inset = rawInset < .01 ? 0.0 : rawInset;
      if ((_canvasInset - inset).abs() > .01 ||
          (inset == 0 && _canvasInset != 0)) {
        _widthAnchor = _visiblePage()?.$1;
        setState(() => _canvasInset = inset);
      }
      _onScrollAfterGeometry();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onScrollAfterGeometry() {
    if (_canvasInset == 0 && _widthAnchor == null && _handoffArmed) {
      // A width-changing layout must finish before measuring the handoff.
      _tryScheduleHandoff();
    }
    final box = _readerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    if (box.localToGlobal(Offset.zero).dy > MediaQuery.paddingOf(context).top) {
      return;
    }
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _save);
  }

  void _captureResumePoint() {
    final checkpoint = widget.checkpoint;
    if (checkpoint == null || checkpoint.chapterId != widget.chapter.id) {
      _resumeIndex = 0;
      _resumeFraction = 0;
      return;
    }
    final byId = widget.chapter.pages.indexWhere(
      (page) => page.id == checkpoint.pageId,
    );
    _resumeIndex = byId >= 0
        ? byId
        : checkpoint.pageIndex.clamp(0, widget.chapter.pages.length - 1);
    _resumeFraction = checkpoint.relativeOffset.isFinite
        ? checkpoint.relativeOffset.clamp(0.0, 1.0)
        : 0.0;
  }

  @override
  void initState() {
    super.initState();
    _captureResumePoint();
    _returnRestorePending = widget.returnAnchor != null;
    _needsUpwardRearm = _returnRestorePending;
    if (_returnRestorePending) _canvasInset = 0;
    _lastOffset = widget.scrollController.hasClients
        ? widget.scrollController.offset
        : null;
    widget.scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void didUpdateWidget(covariant InlineChapterReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      _observedPosition?.isScrollingNotifier.removeListener(_onScroll);
      _observedPosition = null;
      _lastOffset = null;
      widget.scrollController.addListener(_onScroll);
    }
    if (oldWidget.chapter.id != widget.chapter.id) {
      _handedOff = _handoffArmed = false;
      _canvasInset = 16;
      _canvasWidth = 0;
      _widthAnchor = null;
      _captureResumePoint();
      WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
    }
  }

  void _onScroll() {
    if (!mounted || !widget.scrollController.hasClients) return;
    final position = widget.scrollController.position;
    if (_observedPosition != position) {
      _observedPosition?.isScrollingNotifier.removeListener(_onScroll);
      _observedPosition = position;
      position.isScrollingNotifier.addListener(_onScroll);
    }
    final offset = position.pixels;
    final controller = widget.scrollController;
    if (controller is ReaderScrollController &&
        controller.dragging &&
        _lastOffset != null &&
        (offset - _lastOffset!).abs() > .5) {
      // A gesture may start on the synopsis above this widget. The shared
      // scroll position still tells us its direction once artwork enters view.
      _setScrollIntent(offset > _lastOffset!);
    }
    if (_downwardIntent &&
        !_needsUpwardRearm &&
        position.isScrollingNotifier.value &&
        _lastOffset != null &&
        offset > _lastOffset! + .5) {
      _handoffArmed = true;
    }
    _lastOffset = offset;
    if (_handedOff) return;
    // isScrollingNotifier can fire from applyContentDimensions. All geometry
    // reads belong in the post-frame callback, after the viewport is laid out.
    _scheduleHeaderVisibility();
  }

  void _setScrollIntent(bool downward) {
    _downwardIntent = downward;
  }

  void _scheduleReturnRestore() {
    if (!_returnRestorePending || _returnRestoreScheduled || !mounted) return;
    _returnRestoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _returnRestoreScheduled = false;
      if (!_returnRestorePending) return;
      final anchor = widget.returnAnchor;
      final controller = widget.scrollController;
      final box = _readerKey.currentContext?.findRenderObject();
      if (!mounted ||
          anchor == null ||
          !_readyPages.contains(anchor.pageId) ||
          !controller.hasClients ||
          !controller.position.hasContentDimensions ||
          box is! RenderBox ||
          !box.hasSize) {
        return;
      }
      final target =
          controller.offset +
          box.localToGlobal(Offset.zero).dy -
          MediaQuery.paddingOf(context).top -
          anchor.viewportOffset;
      if (controller is ReaderScrollController) controller.freeze();
      controller.jumpTo(
        target.clamp(
          controller.position.minScrollExtent,
          controller.position.maxScrollExtent,
        ),
      );
      _lastOffset = controller.offset;
      _returnRestorePending = false;
      _handoffArmed = _handedOff = _downwardIntent = false;
      widget.onReturnRestored?.call();
      // Re-evaluate the upward rearm even when the return has no fling left.
      _scheduleHeaderVisibility();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _tryScheduleHandoff() {
    if (!mounted || !widget.scrollController.hasClients) return;
    final box = _readerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final readingLine = MediaQuery.paddingOf(context).top;
    final controller = widget.scrollController;
    final dragging =
        controller is ReaderScrollController && controller.dragging;
    if (_canvasInset == 0 &&
        _widthAnchor == null &&
        _handoffArmed &&
        !_handedOff &&
        !_handoffScheduled &&
        _pointers.isEmpty &&
        _downwardIntent &&
        !_needsUpwardRearm &&
        !dragging &&
        _appActive &&
        ModalRoute.isCurrentOf(context) != false &&
        top <= readingLine) {
      _handoffScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _handoff());
    }
  }

  Future<void> _handoff() async {
    _handoffScheduled = false;
    if (!mounted ||
        _handedOff ||
        _canvasInset != 0 ||
        _widthAnchor != null ||
        !_downwardIntent ||
        _needsUpwardRearm ||
        _pointers.isNotEmpty ||
        !widget.scrollController.hasClients ||
        !_appActive ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final controller = widget.scrollController;
    if (controller is ReaderScrollController && controller.dragging) return;
    final readingLine = MediaQuery.paddingOf(context).top;
    final box = _readerKey.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        !box.hasSize ||
        box.localToGlobal(Offset.zero).dy > readingLine) {
      return;
    }
    final visiblePage = _visiblePage();
    if (visiblePage == null) return;
    final checkpoint = visiblePage.$1;
    if (!_readyPages.contains(checkpoint.pageId)) return;
    final velocity = controller is ReaderScrollController
        ? controller.velocity
        : 0.0;
    _handedOff = true;
    _saveDebounce?.cancel();
    widget.store.checkpoint(checkpoint);
    if (controller is ReaderScrollController) controller.freeze();
    await widget.onHandoff(
      ReaderHandoff(
        pageId: checkpoint.pageId,
        pageIndex: checkpoint.pageIndex,
        relativeOffset: checkpoint.relativeOffset,
        palette: widget.palette,
        initialScrollOffset: _standaloneOffset(checkpoint, box.size.width),
        sourceCanvasWidth: box.size.width,
        viewportOffset: visiblePage.$2,
        scrollVelocity: velocity,
      ),
    );
    // A returned preview only hands off again after a fresh downward gesture.
    if (!mounted) return;
    _handoffArmed = _handedOff = _downwardIntent = false;
  }

  /// Measure a point on actual visible artwork, including the cropped first page.
  (ReadingCheckpoint, double)? _visiblePage() {
    final media = MediaQuery.of(context);
    final viewportTop = media.padding.top;
    final viewportBottom =
        media.size.height - media.padding.bottom - media.viewInsets.bottom;
    for (
      var index = _resumeIndex;
      index < widget.chapter.pages.length;
      index++
    ) {
      final box = _pageKeys[widget.chapter.pages[index].id]?.currentContext
          ?.findRenderObject();
      if (box is! RenderBox || !box.hasSize || box.size.isEmpty) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.bottom <= viewportTop || rect.top >= viewportBottom) continue;
      final anchor = rect.top.clamp(viewportTop, viewportBottom);
      final fullHeight =
          box.size.width / widget.chapter.pages[index].aspectRatio;
      final crop = index == _resumeIndex ? fullHeight * _resumeFraction : 0.0;
      return (
        _checkpoint(index, (crop + anchor - rect.top) / fullHeight),
        anchor - viewportTop,
      );
    }
    return null;
  }

  double _standaloneOffset(ReadingCheckpoint checkpoint, double width) {
    final pages = widget.chapter.pages;
    var index = pages.indexWhere((page) => page.id == checkpoint.pageId);
    if (index < 0) index = checkpoint.pageIndex.clamp(0, pages.length - 1);
    var offset = readerChapterCoverHeight(width);
    for (var i = 0; i < index; i++) {
      offset += width / pages[i].aspectRatio;
    }
    return offset +
        width / pages[index].aspectRatio * checkpoint.relativeOffset;
  }

  double _inlineOffset(ReadingCheckpoint checkpoint, double width) {
    var offset =
        -width /
        widget.chapter.pages[_resumeIndex].aspectRatio *
        _resumeFraction;
    for (var i = _resumeIndex; i < checkpoint.pageIndex; i++) {
      offset += width / widget.chapter.pages[i].aspectRatio;
    }
    return offset +
        width /
            widget.chapter.pages[checkpoint.pageIndex].aspectRatio *
            checkpoint.relativeOffset;
  }

  bool get _appActive {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  void _save() {
    if (!mounted || _handedOff || ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final checkpoint =
        _completedCheckpoint() ??
        _currentCheckpoint(MediaQuery.paddingOf(context).top);
    if (checkpoint != null) widget.store.checkpoint(checkpoint);
  }

  ReadingCheckpoint? _completedCheckpoint() {
    if (widget.chapter.pages.isEmpty || !_handoffArmed) return null;
    final last = widget.chapter.pages.length - 1;
    final box = _pageKeys[widget.chapter.pages[last].id]?.currentContext
        ?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final media = MediaQuery.of(context);
    final bottom =
        media.size.height - media.padding.bottom - media.viewInsets.bottom;
    return box.localToGlobal(Offset.zero).dy + box.size.height <= bottom + .5
        ? _checkpoint(last, 1)
        : null;
  }

  ReadingCheckpoint? _currentCheckpoint(double readingLine) {
    if (!mounted || widget.chapter.pages.isEmpty) return null;
    final box = _readerKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.width <= 0) return null;
    final width = box.size.width;
    var offset = readingLine - box.localToGlobal(Offset.zero).dy;
    if (offset < 0) return null;
    final pages = widget.chapter.pages;
    var index = _resumeIndex;
    final firstHeight = width / pages[index].aspectRatio;
    final crop = firstHeight * _resumeFraction;
    if (offset <= firstHeight - crop) {
      return _checkpoint(index, (crop + offset) / firstHeight);
    }
    offset -= firstHeight - crop;
    for (index = _resumeIndex + 1; index < pages.length; index++) {
      final height = width / pages[index].aspectRatio;
      if (offset <= height || index == pages.length - 1) {
        return _checkpoint(index, offset / height);
      }
      offset -= height;
    }
    return _checkpoint(pages.length - 1, 1);
  }

  ReadingCheckpoint _checkpoint(int index, double fraction) =>
      ReadingCheckpoint(
        mangaId: widget.manga.id,
        chapterId: widget.chapter.id,
        pageId: widget.chapter.pages[index].id,
        pageIndex: index,
        relativeOffset: fraction.clamp(0.0, 1.0),
        updatedAt: DateTime.now(),
        progress: ((index + fraction) / widget.chapter.pages.length).clamp(
          0.0,
          1.0,
        ),
      );

  bool _likeChapter() => widget.onDoubleTapLike?.call() ?? false;

  void _pageReady(int index) {
    if (!mounted || index >= widget.chapter.pages.length) return;
    _readyPages.add(widget.chapter.pages[index].id);
    _scheduleHeaderVisibility();
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _observedPosition?.isScrollingNotifier.removeListener(_onScroll);
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      _pointers.add(event.pointer);
      _downwardIntent = false;
    },
    onPointerUp: (event) {
      _pointers.remove(event.pointer);
      _onScroll();
    },
    onPointerCancel: (event) {
      _pointers.remove(event.pointer);
      _downwardIntent = false;
    },
    onPointerMove: (event) {
      if (_pointers.length != 1) return;
      if (event.delta.dy.abs() > event.delta.dx.abs() &&
          event.delta.dy.abs() > .5) {
        _setScrollIntent(event.delta.dy < 0);
      }
    },
    onPointerSignal: (event) {
      if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
        _setScrollIntent(event.scrollDelta.dy > 0);
      }
    },
    child: ColoredBox(
      color: widget.palette.background,
      key: _transitionKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (_returnRestorePending) _scheduleReturnRestore();
          final reduced =
              MediaQuery.disableAnimationsOf(context) ||
              MediaQuery.accessibleNavigationOf(context);
          final inset = reduced ? 0.0 : _canvasInset;
          final width = constraints.maxWidth - inset * 2;
          final widthChanged = _canvasWidth != width;
          final anchor = _widthAnchor;
          if (_canvasWidth > 0 && anchor != null && width != _canvasWidth) {
            final controller = widget.scrollController;
            if (controller is ReaderScrollController) {
              controller.preserveLayoutAnchor(
                _inlineOffset(anchor, width) -
                    _inlineOffset(anchor, _canvasWidth),
              );
            }
          }
          _canvasWidth = width;
          _widthAnchor = null;
          if (widthChanged) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _scheduleHeaderVisibility();
            });
          }
          final pages = widget.chapter.pages;
          final start = _resumeIndex;
          final height = width / pages[start].aspectRatio;
          final crop = height * _resumeFraction;
          // Even a short first page or resumed tail needs enough scroll range for its reading
          // line to reach the top and hand off after the user's drag ends.
          return Padding(
            key: const ValueKey('continue-artwork-inset'),
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: ClipRRect(
              key: const ValueKey('continue-artwork-frame'),
              borderRadius: BorderRadius.circular(12 * inset / 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: MediaQuery.sizeOf(context).height,
                ),
                child: Column(
                  key: _readerKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (crop > 0)
                      ClipRect(
                        key: _pageKey(start),
                        child: SizedBox(
                          height: (height - crop).clamp(0.0, height),
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: height,
                            maxHeight: height,
                            child: Transform.translate(
                              offset: Offset(0, -crop),
                              child: ReaderPanel(
                                onPageReady: () => _pageReady(start),
                                key: ValueKey(pages[start].id),
                                page: pages[start],
                                chapterNumber: widget.chapter.number,
                                onDoubleTapFavourite: _likeChapter,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        key: _pageKey(start),
                        child: ReaderPanel(
                          onPageReady: () => _pageReady(start),
                          key: ValueKey(pages[start].id),
                          page: pages[start],
                          chapterNumber: widget.chapter.number,
                          onDoubleTapFavourite: _likeChapter,
                        ),
                      ),
                    for (var i = start + 1; i < pages.length; i++)
                      SizedBox(
                        key: _pageKey(i),
                        child: ReaderPanel(
                          onPageReady: () => _pageReady(i),
                          key: ValueKey(pages[i].id),
                          page: pages[i],
                          chapterNumber: widget.chapter.number,
                          onDoubleTapFavourite: _likeChapter,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 28, 20, 44),
                      child: FilledButton(
                        onPressed: widget.onNext,
                        style: FilledButton.styleFrom(
                          backgroundColor: widget.palette.surface,
                          foregroundColor: widget.palette.surfaceForeground,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: Text(
                          widget.onNext == null
                              ? 'СҮҮЛИЙН БҮЛЭГ ДУУСЛАА'
                              : 'ДАРААГИЙН БҮЛЭГ',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
