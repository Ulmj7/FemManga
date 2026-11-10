import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/audio/audio_engine.dart';
import '../../core/audio/reader_audio_api.dart';
import '../../core/audio/reader_audio_panel.dart';
import '../../core/audio/reader_audio_service.dart';
import '../../core/catalog_loader.dart';
import '../../core/history/reading_history_sync.dart';
import '../../core/widgets/catalog_load_state.dart';
import '../../core/local_state.dart';
import '../../core/network/api_failure.dart';
import '../../core/widgets.dart';
import '../../core/reader/reader_canvas.dart';
import '../../core/reader/reader_options_menu.dart';
import '../../core/reader/reader_auto_scroll.dart';
import '../../core/reader/reader_scroll_speed_sheet.dart';
import '../../core/reader/reader_scroll_controller.dart';
import 'reader_routes.dart';
import 'reader_comments_page.dart';
import 'widgets/episode_like_button.dart';
import '../../core/theme/manga_detail_theme.dart';
import '../../core/comments/comment_models.dart';
import '../../core/comments/comment_sheet.dart';
import '../../core/comments/comments_service.dart';
import '../../core/comments/live_comments.dart';
import '../../core/media/media_player.dart';
import '../chat/chat_navigation.dart';
import '../home/home_routes.dart';
import '../manga_detail/manga_detail_routes.dart';
import '../profile/profile_navigation.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.mangaId,
    required this.chapterId,
    this.start = false,
    this.offline = false,
    this.returnTo,
    this.handoff,
  });
  final String mangaId, chapterId;
  final bool start, offline;
  final String? returnTo;
  final ReaderHandoff? handoff;
  @override
  ConsumerState<ReaderScreen> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static int _openReaders = 0;
  static const _canvasMaxWidth = 760.0;
  late final ReaderScrollController scroll;
  final transform = TransformationController();
  Timer? debounce;
  bool chrome = true, restored = false;
  double pageWidth = 0;
  final pointers = <int>{};
  Offset pointerStart = Offset.zero;
  bool multiTouch = false;
  bool immersive = false;
  bool disposing = false;
  bool _leaving = false, _scrollSyncScheduled = false;
  bool _returningToDetail = false;
  bool _upwardReturnIntent = false, _scrollReturning = false;
  bool scrollInitialized = false;
  bool composingComment = false;
  bool _commentsPageOpen = false;
  final _commentFocus = FocusNode();
  String? _composerChapterId;
  double? _composerScrollOffset;
  ChapterSummary? _continuation;
  String? _loadingContinuation, _failedContinuation;
  ApiFailure? _continuationFailure;
  final _pendingEpisodeLikes = <String>{};
  String? replyTarget;
  CommentEdit? editingComment;

  /// Server comments being answered or edited; only used with live comments.
  ApiComment? liveReplyTo, liveEditing;

  Future<void> _openCommentsPage(ChapterSummary active) async {
    final detail = manga;
    if (_commentsPageOpen || detail == null || !mounted) return;
    _stopAutoScroll();
    scroll.freeze();
    save();
    final offset = scroll.hasClients ? scroll.offset : null;
    final userId = readCurrentUserId(ref);
    final user = readChatUser(ref, userId);
    final comments = ref.read(commentsServiceProvider);
    final avatar = readProfileAvatarPath(ref, userId) ?? user?.avatarPath;
    setState(() => _commentsPageOpen = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ReaderCommentsPage(
            manga: detail,
            chapter: active,
            service: comments,
            currentUserId: userId,
            author: user?.name ?? 'Та',
            avatarPath: avatar,
          ),
        ),
      );
    } finally {
      if (mounted && !disposing) {
        setState(() => _commentsPageOpen = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !disposing && offset != null && scroll.hasClients) {
            scroll.jumpTo(
              offset.clamp(
                scroll.position.minScrollExtent,
                scroll.position.maxScrollExtent,
              ),
            );
          }
        });
      }
    }
  }

  void _liveCompose({ApiComment? reply, ApiComment? edit}) {
    _prepareComposer(reply?.targetId ?? edit?.targetId);
    setState(() {
      liveReplyTo = reply;
      liveEditing = edit;
      replyTarget = null;
      editingComment = null;
      composingComment = true;
    });
  }

  void _editComment(CommentEdit edit) {
    _prepareComposer();
    setState(() {
      editingComment = edit;
      composingComment = true;
    });
  }

  void _closeEdit() => _closeComposer();

  ReaderAutoScroll? autoScroll;
  bool _autoScrollIntent = false;
  bool endCommentsVisible = false;
  bool keyboardVisible = false;
  bool _restoreScheduled = false;
  final _optionsMenuKey = GlobalKey();
  bool _speedPopupOpen = false;
  bool _audioPlaying = false, _audioPanelOpen = false;
  String? _audioChapterId;
  void _setAudioPlaying(bool playing) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      final audible =
          playing &&
          _audioPanelOpen &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed);
      if (mounted && !disposing && _audioPlaying != audible) {
        setState(() => _audioPlaying = audible);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _refreshComments() {
    if (mounted && !disposing) {
      setState(() {
        if (editingComment != null && !editingComment!.exists) {
          editingComment = null;
        }
      });
    }
  }

  void _stopAutoScroll() {
    _autoScrollIntent = false;
    autoScroll?.stop();
  }

  bool get _autoScrolling =>
      autoScroll?.running == true ||
      (_autoScrollIntent && _loadingContinuation != null);

  void _startAutoScroll() {
    _autoScrollIntent = true;
    autoScroll?.start();
  }

  double _artworkEnd() {
    var end = 0.0;
    for (final entry in readerChapters.indexed) {
      if (entry.$1 > 0) end += readerChapterTransitionHeight;
      end += readerChapterCoverHeight(pageWidth);
      for (final page in entry.$2.pages) {
        end += pageWidth / page.aspectRatio;
      }
    }
    return end;
  }

  double _autoScrollEnd() =>
      (_artworkEnd() -
              (scroll.hasClients ? scroll.position.viewportDimension : 0))
          .clamp(0.0, double.infinity);
  void _prepareComposer([String? chapterId]) {
    _stopAutoScroll();
    scroll.freeze();
    save();
    _composerScrollOffset ??= scroll.hasClients ? scroll.offset : null;
    _composerChapterId =
        chapterId ?? activeChapterId ?? chapter?.id ?? widget.chapterId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && composingComment) _commentFocus.requestFocus();
    });
  }

  void _compose({String? reply, String? chapterId}) {
    _prepareComposer(chapterId);
    setState(() {
      replyTarget = reply;
      editingComment = null;
      liveReplyTo = liveEditing = null;
      composingComment = true;
    });
  }

  void _closeComposer() {
    final offset = _composerScrollOffset;
    FocusScope.of(context).unfocus();
    setState(() {
      composingComment = false;
      _composerChapterId = null;
      _composerScrollOffset = null;
      replyTarget = null;
      editingComment = null;
      liveReplyTo = liveEditing = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !disposing &&
          !_leaving &&
          !composingComment &&
          offset != null &&
          scroll.hasClients) {
        scroll.jumpTo(
          offset.clamp(
            scroll.position.minScrollExtent,
            scroll.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  @override
  void didChangeMetrics() {
    final inset = View.of(context).viewInsets.bottom;
    if (keyboardVisible && inset == 0 && composingComment) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeComposer();
      });
    }
    keyboardVisible = inset > 0;
    if (keyboardVisible) _stopAutoScroll();
  }

  Future<void> _showScrollSpeed(MangaDetailPalette palette) async {
    if (_speedPopupOpen || !mounted) return;
    _stopAutoScroll();
    final box = _optionsMenuKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    _speedPopupOpen = true;
    try {
      await showDialog<void>(
        context: context,
        useSafeArea: false,
        barrierColor: Colors.transparent,
        builder: (popupContext) => LayoutBuilder(
          builder: (context, constraints) {
            final padding = MediaQuery.paddingOf(context);
            final keyboard = MediaQuery.viewInsetsOf(context).bottom;
            final leftLimit = padding.left + 8;
            final rightLimit = constraints.maxWidth - padding.right - 8;
            final width = (rightLimit - leftLimit).clamp(0.0, 280.0);
            final left = (anchor.right - width).clamp(
              leftLimit,
              rightLimit - width,
            );
            final bottom =
                constraints.maxHeight - padding.bottom - keyboard - 8;
            final top = (anchor.bottom + 2).clamp(padding.top + 8, bottom - 1);
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  width: width,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: bottom - top),
                    child: Material(
                      key: const ValueKey('reader-scroll-speed-popup'),
                      color: palette.surface.withValues(alpha: .88),
                      surfaceTintColor: Colors.transparent,
                      shadowColor: Colors.black.withValues(alpha: .34),
                      elevation: 12,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: palette.foreground.withValues(alpha: .08),
                        ),
                      ),
                      child: ReaderScrollSpeedSheet(
                        palette: palette,
                        initialSpeed: autoScroll?.speed ?? 40,
                        onChanged: (speed) {
                          autoScroll?.speed = speed;
                          store.setFeature('reader.autoScroll.v1', {
                            'speed': speed,
                          });
                        },
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      _speedPopupOpen = false;
    }
  }

  late LocalState store;

  /// Sends the reading position to the account; null keeps it on the device.
  ReadingHistorySync? history;

  /// Background audio from the API; null keeps the catalog's own audio.
  ReaderAudioService? audioService;
  MangaDetailData? manga;
  ChapterSummary? chapter;
  List<ChapterSummary> readerChapters = const [];
  String? activeChapterId;
  bool get continuous => store.preferences['continuousReader'] ?? false;
  double get zoom => transform.value.getMaxScaleOnAxis();
  @override
  void initState() {
    super.initState();
    if (widget.handoff != null) chrome = false;
    immersive = widget.handoff == null;
    if (immersive) _openReaders++;
    WidgetsBinding.instance.addObserver(this);
    CommentSession.revision.addListener(_refreshComments);
    MediaFocus.register(this, _stopAutoScroll);
    if (immersive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    store = ref.read(localStateProvider);
    history = ref.read(readingHistoryProvider);
    audioService = ref.read(readerAudioServiceProvider);
    if (!scrollInitialized) {
      final media = MediaQuery.of(context);
      final targetWidth = (media.size.width - media.padding.horizontal)
          .clamp(0.0, _canvasMaxWidth)
          .toDouble();
      final initialOffset = _handoffOffset(targetWidth);
      final viewportOffset = widget.handoff?.restoreInitialPosition == true
          ? widget.handoff!.viewportOffset
          : 0.0;
      scroll = ReaderScrollController(
        initialScrollOffset:
            (initialOffset - (viewportOffset.isFinite ? viewportOffset : 0.0))
                .clamp(0.0, double.infinity),
        keepScrollOffset: false,
      );
      scroll.addListener(_onReaderScroll);
      scrollInitialized = true;
      autoScroll = ReaderAutoScroll(
        vsync: this,
        scroll: scroll,
        endOffset: _autoScrollEnd,
      )..addListener(_refreshComments);
      final savedSpeed = store.feature('reader.autoScroll.v1')['speed'];
      if (savedSpeed is num && savedSpeed.isFinite) {
        autoScroll!.speed = savedSpeed.toDouble();
      }
    }
  }

  double _handoffOffset(double width) {
    final handoff = widget.handoff;
    if (handoff == null || !handoff.restoreInitialPosition) return 0;
    final initial = handoff.initialScrollOffset;
    final sourceWidth = handoff.sourceCanvasWidth;
    if (initial != null && initial.isFinite) {
      return sourceWidth != null && sourceWidth.isFinite && sourceWidth > 0
          ? initial * width / sourceWidth
          : initial;
    }
    // Older callers only supply a page identity/fraction. Resolve that before
    // the first layout too, rather than briefly showing the chapter cover.
    final pages = ref
        .read(catalogProvider)
        .find(widget.mangaId)
        ?.chapters
        .where((chapter) => chapter.id == widget.chapterId)
        .firstOrNull
        ?.pages;
    if (pages == null ||
        pages.isEmpty ||
        pages.any(
          (page) => !page.aspectRatio.isFinite || page.aspectRatio <= 0,
        )) {
      return 0;
    }
    var index = pages.indexWhere((page) => page.id == handoff.pageId);
    if (index < 0) index = handoff.pageIndex.clamp(0, pages.length - 1);
    var offset = readerChapterCoverHeight(width);
    for (var i = 0; i < index; i++) {
      offset += width / pages[i].aspectRatio;
    }
    final fraction = handoff.relativeOffset.isFinite
        ? handoff.relativeOffset.clamp(0.0, 1.0)
        : 0.0;
    return offset + width / pages[index].aspectRatio * fraction;
  }

  void _onReaderScroll() {
    if (!mounted || disposing || _leaving) return;
    // Scroll activity also changes during layout. Update the toolbar only
    // after that layout has finished.
    if (!_scrollSyncScheduled) {
      _scrollSyncScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollSyncScheduled = false;
        if (!mounted || disposing || _leaving) return;
        if (scroll.hasClients &&
            scroll.position.hasViewportDimension &&
            scroll.position.hasContentDimensions) {
          final visible =
              !continuous &&
              scroll.offset + scroll.position.viewportDimension >=
                  _artworkEnd();
          if (visible != endCommentsVisible) {
            setState(() => endCommentsVisible = visible);
          }
        }
        _syncActiveChapterFromScroll();
        _maybeReturnToInline();
        _maybeLoadContinuation();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 350), save);
  }

  bool get _canReturnToInline =>
      mounted &&
      !disposing &&
      !_leaving &&
      !_scrollReturning &&
      !_returningToDetail &&
      restored &&
      widget.handoff?.onReturnToDetail != null &&
      _upwardReturnIntent &&
      !composingComment &&
      !_commentsPageOpen &&
      !_speedPopupOpen &&
      !_audioPanelOpen &&
      !keyboardVisible &&
      !multiTouch &&
      zoom <= 1.01 &&
      pointers.isEmpty &&
      scroll.hasClients &&
      scroll.position.hasContentDimensions &&
      scroll.position.hasViewportDimension &&
      !scroll.dragging &&
      ModalRoute.isCurrentOf(context) != false &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  void _maybeReturnToInline() {
    if (!_canReturnToInline ||
        chapter == null ||
        chapter!.pages.isEmpty ||
        pageWidth <= 0) {
      return;
    }
    // Detail's canvas starts with artwork, while standalone Reader has a cover.
    // Cross back only after that artwork's top moves below the 48px reading bar.
    final artworkTop = readerChapterCoverHeight(pageWidth) - scroll.offset;
    if (artworkTop <= 48) return;
    unawaited(_returnToInline(artworkTop));
  }

  Future<void> _returnToInline(double artworkTop) async {
    if (!_canReturnToInline) return;
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context);
    if (router != null ? !router.canPop() : !navigator.canPop()) return;
    final current = chapter!;
    final anchor = ReaderReturnAnchor(
      chapterId: current.id,
      pageId: current.pages.first.id,
      viewportOffset: artworkTop,
      scrollVelocity: scroll.velocity.clamp(-8000.0, 0.0),
    );
    setState(() => _scrollReturning = true);
    _upwardReturnIntent = false;
    _stopAutoScroll();
    debounce?.cancel();
    scroll.freeze();
    final handoff = widget.handoff!;
    var ready = false;
    var returned = false;
    try {
      ready = await handoff.onReturnToDetail!(anchor);
      if (!mounted || disposing) return;
      if (ready &&
          !_leaving &&
          !_returningToDetail &&
          ModalRoute.isCurrentOf(context) != false &&
          pointers.isEmpty &&
          !composingComment &&
          !_commentsPageOpen &&
          !_speedPopupOpen &&
          !_audioPanelOpen &&
          !keyboardVisible &&
          !multiTouch &&
          !scroll.dragging &&
          zoom <= 1.01 &&
          (WidgetsBinding.instance.lifecycleState == null ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed)) {
        _prepareToLeave();
        if (router != null) {
          router.pop();
        } else {
          navigator.pop();
        }
        returned = true;
      }
    } catch (_) {
      // The still-mounted Reader remains usable if Detail cannot prepare.
      if (mounted && !disposing) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Үргэлжлүүлэх хэсэгт буцаж чадсангүй. Дахин дээш гүйлгэнэ үү.',
            ),
          ),
        );
      }
    } finally {
      if (ready && !returned) {
        handoff.onReturnToDetailCancelled?.call(anchor);
      }
      if (mounted && !disposing && !_leaving) {
        setState(() => _scrollReturning = false);
      }
    }
  }

  bool _readerScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      final delta = notification.scrollDelta ?? 0;
      if (delta != 0) _upwardReturnIntent = delta < 0;
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      if (notification.overscroll != 0) {
        _upwardReturnIntent = notification.overscroll < 0;
      }
    }
    if (notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification ||
        notification is OverscrollNotification) {
      _onReaderScroll();
    }
    return false;
  }

  void _maybeLoadContinuation() {
    if (_commentsPageOpen) return;
    final next = _continuation;
    if (!mounted ||
        disposing ||
        _leaving ||
        !continuous ||
        widget.offline ||
        ModalRoute.isCurrentOf(context) == false ||
        !restored ||
        next == null ||
        !next.readable ||
        !next.requiresAccessCheck ||
        _loadingContinuation != null ||
        _failedContinuation == next.id ||
        !scroll.hasClients ||
        pageWidth <= 0) {
      return;
    }
    // Fetch the next manifest only near the last loaded artwork. Its pages
    // append to this canvas; the current scroll anchor and route stay intact.
    final viewport = scroll.position.viewportDimension;
    if (_artworkEnd() - scroll.offset <= viewport * 2) {
      unawaited(_loadContinuation(next));
    }
  }

  Future<void> _loadContinuation(
    ChapterSummary next, {
    bool retry = false,
  }) async {
    if (!mounted || disposing || _leaving) return;
    final loader = ref.read(catalogLoaderProvider);
    if (loader == null ||
        widget.offline ||
        disposing ||
        _leaving ||
        _loadingContinuation != null ||
        !next.readable) {
      return;
    }
    final seriesId = widget.mangaId;
    setState(() {
      _loadingContinuation = next.id;
      _failedContinuation = null;
      _continuationFailure = null;
    });
    try {
      if (retry) loader.retryEpisode(seriesId, next.id);
      final data = await loader.fetchEpisode(seriesId, next.id);
      final loaded = data.chapters.where((c) => c.id == next.id).firstOrNull;
      if (loaded == null || (loaded.readable && loaded.pages.isEmpty)) {
        throw const ApiFailure('Энэ бүлэгт унших зураг байхгүй байна.');
      }
      if (loaded.readable && loaded.pages.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final lifecycle = WidgetsBinding.instance.lifecycleState;
          if (mounted &&
              !disposing &&
              !_leaving &&
              continuous &&
              _autoScrollIntent &&
              pointers.isEmpty &&
              !composingComment &&
              ModalRoute.isCurrentOf(context) != false &&
              (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
            autoScroll?.start();
          }
        });
      }
    } catch (error) {
      if (mounted && !disposing && widget.mangaId == seriesId) {
        setState(() {
          _failedContinuation = next.id;
          _continuationFailure = ApiFailure.from(error);
        });
      }
    } finally {
      if (mounted && !disposing && widget.mangaId == seriesId) {
        setState(() => _loadingContinuation = null);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (disposing || _leaving) return;
    if (state != AppLifecycleState.resumed) {
      _setAudioPlaying(false);
      _stopAutoScroll();
      save();
      unawaited(history?.flush());
      MediaFocus.pauseAll();
    }
  }

  void save({bool notify = true}) {
    final c = chapter;
    if (composingComment ||
        _commentsPageOpen ||
        !restored ||
        c == null ||
        !c.readable ||
        c.pages.isEmpty ||
        pageWidth <= 0 ||
        !scroll.hasClients) {
      return;
    }
    if (continuous && readerChapters.isNotEmpty) {
      _saveContinuous(notify: notify);
      return;
    }
    final coverHeight = readerChapterCoverHeight(pageWidth);
    double offset = (scroll.offset - coverHeight).clamp(0, double.infinity);
    double total = coverHeight;
    var index = 0;
    bool found = false;
    for (var i = 0; i < c.pages.length; i++) {
      final height = pageWidth / c.pages[i].aspectRatio;
      if (!found && offset >= height && i < c.pages.length - 1) {
        offset -= height;
        index++;
      } else {
        found = true;
      }
      total += height;
    }
    if (scroll.offset + scroll.position.viewportDimension >= total - .5) {
      _checkpointFor(c, c.pages.length - 1, 1, notify: notify);
      return;
    }
    store.checkpoint(
      ReadingCheckpoint(
        mangaId: widget.mangaId,
        chapterId: c.id,
        pageId: c.pages[index].id,
        pageIndex: index,
        relativeOffset: (offset / (pageWidth / c.pages[index].aspectRatio))
            .clamp(0, 1),
        updatedAt: DateTime.now(),
        progress: ((scroll.offset + scroll.position.viewportDimension) / total)
            .clamp(0, 1),
      ),
      notify: notify,
    );
  }

  void _saveContinuous({bool notify = true}) {
    if (!scroll.hasClients || pageWidth <= 0) return;
    // Completion is based on the trailing artwork edge, not the reading line.
    // Only mark the chapter containing the viewport top, never unseen chapters.
    var cursor = 0.0;
    final viewportBottom = scroll.offset + scroll.position.viewportDimension;
    for (final entry in readerChapters.indexed) {
      final section = entry.$2;
      if (entry.$1 > 0) cursor += readerChapterTransitionHeight;
      final start = cursor;
      cursor += readerChapterCoverHeight(pageWidth);
      for (final page in section.pages) {
        cursor += pageWidth / page.aspectRatio;
      }
      if (section.pages.isNotEmpty &&
          scroll.offset >= start &&
          scroll.offset < cursor &&
          viewportBottom >= cursor - .5) {
        _checkpointFor(section, section.pages.length - 1, 1, notify: notify);
        return;
      }
    }
    var offset = scroll.offset.clamp(0, double.infinity);
    for (
      var sectionIndex = 0;
      sectionIndex < readerChapters.length;
      sectionIndex++
    ) {
      final section = readerChapters[sectionIndex];
      if (sectionIndex > 0 && offset < readerChapterTransitionHeight) {
        final previous = readerChapters[sectionIndex - 1];
        if (offset < readerChapterTransitionHeight / 2 &&
            previous.pages.isNotEmpty) {
          _checkpointFor(
            previous,
            previous.pages.length - 1,
            1,
            notify: notify,
          );
        } else if (section.pages.isNotEmpty) {
          _checkpointFor(section, 0, 0, notify: notify);
        }
        return;
      }
      if (sectionIndex > 0) offset -= readerChapterTransitionHeight;
      final coverHeight = readerChapterCoverHeight(pageWidth);
      if (offset < coverHeight && section.pages.isNotEmpty) {
        _checkpointFor(section, 0, 0, notify: notify);
        return;
      }
      offset = (offset - coverHeight).clamp(0, double.infinity);
      for (var index = 0; index < section.pages.length; index++) {
        final height = pageWidth / section.pages[index].aspectRatio;
        if (offset <= height) {
          _checkpointFor(
            section,
            index,
            (offset / height).clamp(0, 1),
            notify: notify,
          );
          return;
        }
        offset -= height;
      }
      if (sectionIndex == readerChapters.length - 1 &&
          section.pages.isNotEmpty) {
        _checkpointFor(section, section.pages.length - 1, 1, notify: notify);
        return;
      }
    }
  }

  void _syncActiveChapterFromScroll() {
    if (!mounted ||
        disposing ||
        composingComment ||
        _commentsPageOpen ||
        !restored ||
        !continuous ||
        !scroll.hasClients ||
        pageWidth <= 0 ||
        readerChapters.isEmpty) {
      return;
    }

    // The toolbar represents the chapter title currently crossing the reading
    // line. A new chapter becomes active halfway through its transition card,
    // exactly when that chapter's title is visually introduced.
    final readingLine = scroll.offset + 48;
    var cursor = readerChapterCoverHeight(pageWidth);
    var active = readerChapters.first;
    for (
      var sectionIndex = 0;
      sectionIndex < readerChapters.length;
      sectionIndex++
    ) {
      final section = readerChapters[sectionIndex];
      if (sectionIndex > 0) {
        if (readingLine >= cursor + readerChapterTransitionHeight / 2) {
          active = section;
        }
        cursor +=
            readerChapterTransitionHeight + readerChapterCoverHeight(pageWidth);
      }
      for (final page in section.pages) {
        cursor += pageWidth / page.aspectRatio;
      }
    }

    if (activeChapterId != active.id) {
      setState(() => activeChapterId = active.id);
    }
  }

  void _checkpointFor(
    ChapterSummary section,
    int pageIndex,
    double relativeOffset, {
    bool notify = true,
  }) {
    store.checkpoint(
      ReadingCheckpoint(
        mangaId: widget.mangaId,
        chapterId: section.id,
        pageId: section.pages[pageIndex].id,
        pageIndex: pageIndex,
        relativeOffset: relativeOffset,
        updatedAt: DateTime.now(),
        progress: ((pageIndex + relativeOffset) / section.pages.length).clamp(
          0,
          1,
        ),
      ),
      notify: notify,
    );
  }

  void restore(double width) {
    if ((pageWidth == width && restored) || _restoreScheduled) return;
    final initialHandoff =
        !restored && widget.handoff?.restoreInitialPosition == true;
    final persisted = widget.start && !restored
        ? null
        : store.history[widget.chapterId];
    final checkpoint = initialHandoff
        ? ReadingCheckpoint(
            mangaId: widget.mangaId,
            chapterId: widget.chapterId,
            pageId: widget.handoff!.pageId,
            pageIndex: widget.handoff!.pageIndex,
            relativeOffset: widget.handoff!.relativeOffset,
            updatedAt: DateTime.now(),
            progress: 0,
          )
        : persisted;
    pageWidth = width;
    _restoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreScheduled = false;
      if (!mounted || disposing || _leaving || !scroll.hasClients) return;
      if (initialHandoff) {
        // The initial pixels were set before layout: don't render a second jump.
        restored = true;
        _onReaderScroll();
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (ModalRoute.isCurrentOf(context) != false &&
            pointers.isEmpty &&
            (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
          scroll.resumeFling(widget.handoff!.scrollVelocity);
        }
        return;
      }
      var offset = 0.0;
      if (checkpoint != null && chapter!.pages.isNotEmpty) {
        offset += readerChapterCoverHeight(width);
        var index = chapter!.pages.indexWhere((p) => p.id == checkpoint.pageId);
        if (index < 0) {
          index = checkpoint.pageIndex.clamp(0, chapter!.pages.length - 1);
        }
        for (var i = 0; i < index; i++) {
          offset += width / chapter!.pages[i].aspectRatio;
        }
        offset +=
            width /
            chapter!.pages[index].aspectRatio *
            checkpoint.relativeOffset;
      }
      scroll.jumpTo(offset.clamp(0, scroll.position.maxScrollExtent));
      restored = true;
      _onReaderScroll();
    });
  }

  void navigate(ChapterSummary target, {bool start = false}) {
    if (_leaving || disposing) return;
    if (!target.readable) {
      _stopAutoScroll();
      accessSheet(context);
      return;
    }
    _prepareToLeave();
    // Replace chapter routes so Back returns to Detail, not every previous chapter.
    context.pushReplacement(
      ReaderRoutes.location(
        widget.mangaId,
        target.id,
        start: start ? true : null,
        offline: widget.offline,
        returnTo: widget.returnTo,
      ),
      extra: widget.handoff?.forChapterChange(),
    );
  }

  void _prepareToLeave() {
    if (_leaving || disposing) return;
    _leaving = true;
    debounce?.cancel();
    _stopAutoScroll();
    scroll.freeze();
    save();
    unawaited(history?.flush());
    MediaFocus.pauseAll();
  }

  void _back() {
    if (_returningToDetail || disposing) return;
    final router = GoRouter.maybeOf(context);
    final navigator = Navigator.of(context);
    final destination =
        widget.returnTo ??
        MangaDetailRoutes.location(HomeRoutes.home, widget.mangaId);
    _returningToDetail = true;
    try {
      _prepareToLeave();
    } finally {
      // Saving or pausing media must never strand Reader in its leaving state.
      // An explicit destination also removes replaced/duplicate Reader routes.
      if (router != null) {
        router.go(destination);
      } else if (navigator.canPop()) {
        navigator.pop();
      } else {
        _returningToDetail = false;
        _leaving = false;
      }
    }
  }

  bool _toggleFavourite() {
    final value = toggleAccountBookmark(context, ref, widget.mangaId);
    HapticFeedback.selectionClick();
    setState(() {});
    return value;
  }

  bool _likeChapter(ChapterSummary chapter) {
    final loader = ref.read(catalogLoaderProvider);
    if (loader == null ||
        widget.offline ||
        chapter.hasLiked ||
        !_pendingEpisodeLikes.add(chapter.id)) {
      return false;
    }
    unawaited(() async {
      try {
        await loader.setEpisodeLiked(widget.mangaId, chapter.id, true);
      } catch (error) {
        if (mounted && !disposing) {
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

  double _chapterProgress(ChapterSummary active) {
    // The list attaches before its first layout supplies a viewport size.
    if (!scroll.hasClients ||
        !scroll.position.hasViewportDimension ||
        !scroll.position.hasContentDimensions ||
        pageWidth <= 0) {
      return 0;
    }
    var start = 0.0;
    for (final entry in readerChapters.indexed) {
      if (entry.$1 > 0) start += readerChapterTransitionHeight;
      final chapter = entry.$2;
      var height = readerChapterCoverHeight(pageWidth);
      for (final page in chapter.pages) {
        height += pageWidth / page.aspectRatio;
      }
      if (chapter.id == active.id) {
        return ((scroll.offset + scroll.position.viewportDimension - start) /
                height)
            .clamp(0.0, 1.0);
      }
      start += height;
    }
    return 0;
  }

  String? _commentCount(ChapterSummary active, CommentsService? service) {
    if (service != null) {
      final thread = service.peek(CommentTarget.episode(active.id));
      if (thread == null || thread.status != CommentLoad.ready) return null;
      final count = thread.comments
          .where((comment) => !comment.isDeleted && !comment.isReply)
          .map((comment) => comment.id)
          .toSet()
          .length;
      return '$count${thread.hasMore ? '+' : ''}';
    }
    final chapterLabel = '${active.numberLabel}-р бүлэг';
    final seeded =
        manga?.comments
            .where((comment) => comment.chapterLabel == chapterLabel)
            .length ??
        0;
    final local = CommentSession.threads['chapter:${active.id}']?.length ?? 0;
    return '${seeded + local}';
  }

  Widget _chapterNavigation(
    MangaDetailPalette palette,
    ChapterSummary? previous,
    ChapterSummary? next,
  ) {
    final style =
        OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: const StadiumBorder(),
          foregroundColor: palette.foreground,
          disabledForegroundColor: palette.foreground.withValues(alpha: .35),
          backgroundColor: Colors.transparent,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: palette.foreground.withValues(
                alpha: states.contains(WidgetState.disabled) ? .12 : .24,
              ),
            ),
          ),
        );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: OutlinedButton.icon(
              style: style,
              onPressed: previous == null ? null : () => navigate(previous),
              icon: const Icon(Icons.chevron_left_rounded, size: 18),
              label: const Text('Өмнөх'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              style: style.copyWith(
                iconAlignment: IconAlignment.end,
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? palette.accent.withValues(alpha: .2)
                      : palette.accent,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? palette.foreground.withValues(alpha: .4)
                      : palette.accentForeground,
                ),
                side: const WidgetStatePropertyAll(BorderSide.none),
              ),
              onPressed: next == null
                  ? null
                  : () => navigate(next, start: true),
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: Text(next == null ? 'Сүүлийн бүлэг' : 'Үргэлжлүүлэх'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomControls(
    MangaDetailPalette palette,
    ChapterSummary active,
    List<ChapterSummary> ordered,
    ChapterSummary? previous,
    ChapterSummary? next,
    CommentsService? comments,
    CatalogLoader? loader,
  ) => AnimatedBuilder(
    animation: Listenable.merge([scroll, ?comments, CommentSession.revision]),
    builder: (context, _) => Material(
      color: const Color(0xB8202020),
      elevation: 8,
      shadowColor: Colors.black45,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Color(0x1AFFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 512,
        height:
            60.0 +
            (MediaQuery.textScalerOf(context).scale(15) - 15).clamp(0.0, 30.0) *
                2,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  for (final control in <Widget>[
                    _ReaderCompactAction(
                      tooltip: 'Өмнөх бүлэг',
                      onPressed: previous == null
                          ? null
                          : () => navigate(previous),
                      child: const AppSvgIcon(
                        AppIconAssets.chevronLeft,
                        color: Colors.white,
                      ),
                    ),
                    _ReaderCommentAction(
                      count: _commentCount(active, comments),
                      onPressed: () => _openCommentsPage(active),
                    ),
                    Tooltip(
                      message: 'Бүлэг сонгох',
                      child: InkWell(
                        onTap: () {
                          _stopAutoScroll();
                          _showChapterPicker(palette, ordered, active);
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Бүлэг',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Color(0xB3FFFFFF),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: active.numberLabel,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    TextSpan(
                                      text: ' / ${ordered.length}',
                                      style: const TextStyle(
                                        color: Color(0xB3FFFFFF),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (loader != null && !widget.offline)
                      EpisodeLikeButton(
                        key: ValueKey('like:${active.id}'),
                        seriesId: widget.mangaId,
                        chapter: active,
                        foreground: Colors.white,
                      )
                    else
                      _ReaderCompactAction(
                        tooltip: 'Дуртай',
                        onPressed: _toggleFavourite,
                        child: AppSvgIcon(
                          isAccountBookmarked(ref, widget.mangaId)
                              ? AppIconAssets.likeFilled
                              : AppIconAssets.like,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                    _ReaderCompactAction(
                      tooltip: _autoScrolling
                          ? 'Автомат гүйлгэхийг зогсоох'
                          : 'Автомат гүйлгэх',
                      selected: _autoScrolling,
                      selectedColor: palette.accent,
                      onPressed: () {
                        if (_autoScrolling) {
                          _stopAutoScroll();
                        } else {
                          _startAutoScroll();
                        }
                      },
                      child: AppSvgIcon(
                        _autoScrolling
                            ? AppIconAssets.pause
                            : AppIconAssets.arrowDown,
                        color: _autoScrolling ? palette.accent : Colors.white,
                        size: 22,
                      ),
                    ),
                    _ReaderCompactAction(
                      tooltip: 'Дараагийн бүлэг',
                      onPressed: next == null
                          ? null
                          : () => navigate(next, start: true),
                      child: const AppSvgIcon(
                        AppIconAssets.chevronRight,
                        color: Colors.white,
                      ),
                    ),
                  ])
                    Expanded(child: Center(child: control)),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: _chapterProgress(active),
                  child: ColoredBox(
                    color: palette.accent,
                    child: const SizedBox(height: 2),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  List<ReaderCoverComment> _coverComments(
    ChapterSummary section,
    CommentsService? comments,
  ) => comments == null
      ? readerCoverCommentsFor(manga!, section)
      : readerLiveCoverComments(comments, section, widget.mangaId);

  /// The speaker button. With the API it exists only while the server has
  /// audio switched on; without it, it reflects the catalog's own audio.
  Widget _audioButton(MangaDetailPalette palette, ChapterSummary active) {
    final service = audioService;
    if (service == null) {
      return _ReaderToolbarButton(
        tooltip: active.audio == null
            ? 'Энэ бүлэгт дуу байхгүй'
            : _audioPlaying && _audioChapterId == active.id
            ? 'Арын дуу тоглож байна'
            : 'Арын дуу тоглоогүй',
        asset: AppIconAssets.volume,
        muted: !_audioPlaying || _audioChapterId != active.id,
        color: active.audio == null
            ? Colors.white.withValues(alpha: .4)
            : Colors.white,
        onPressed: () => _showAudioPanel(palette, active),
      );
    }
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (service.enabled != true) return const SizedBox.shrink();
        final state = service.stateOf(active.id);
        final available = state.availability == AudioAvailability.available;
        final playing = _audioPlaying && _audioChapterId == active.id;
        return _ReaderToolbarButton(
          key: const ValueKey('reader-audio-button'),
          tooltip: switch (state.availability) {
            AudioAvailability.available =>
              playing ? 'Арын дуу тоглож байна' : 'Арын дуу тоглоогүй',
            AudioAvailability.none => 'Энэ бүлэгт дуу байхгүй',
            AudioAvailability.failed =>
              state.failure?.message ?? 'Дуу ачаалж чадсангүй',
            _ => 'Дуу шалгаж байна',
          },
          asset: AppIconAssets.volume,
          muted: !playing,
          color: available ? Colors.white : Colors.white.withValues(alpha: .4),
          onPressed: () => _showAudioPanel(palette, active, service: service),
        );
      },
    );
  }

  /// Notes on the cover follow server comments as they load, without
  /// rebuilding the whole Reader.
  Widget _coverPanel(
    ChapterSummary section,
    MangaDetailPalette palette,
    CommentsService? comments,
  ) {
    Widget panel() => ReaderChapterCoverPanel(
      key: ValueKey('${section.id}-cover'),
      chapter: section,
      palette: palette,
      mangaTitle: manga!.title,
      cover: chapterCoverFor(manga!, section),
      comments: _coverComments(section, comments),
      scrollController: scroll,
    );
    return comments == null
        ? panel()
        : ListenableBuilder(
            listenable: comments,
            builder: (context, _) => panel(),
          );
  }

  /// Opens the audio sheet. With the API, [service] supplies the chapter's
  /// audio and refreshes its short-lived link; otherwise it is the catalog's.
  Future<void> _showAudioPanel(
    MangaDetailPalette palette,
    ChapterSummary active, {
    ReaderAudioService? service,
  }) async {
    final audio = active.audio;
    ReaderAudio? live;
    if (service != null) {
      final state = await service.load(active.id);
      if (!mounted) return;
      if (state.availability == AudioAvailability.failed) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.failure!.message)));
        return;
      }
      live = state.audio;
    }
    if (service == null ? audio == null : live == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Одоогоор дуу байхгүй.')));
      return;
    }
    MediaFocus.pauseAll();
    _audioPanelOpen = true;
    _audioChapterId = active.id;
    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border(
                  top: BorderSide(
                    color: palette.foreground.withValues(alpha: .09),
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.foreground.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      AppSvgIcon(
                        AppIconAssets.volumeHigh,
                        color: palette.foreground,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${active.numberLabel}-р бүлгийн дуу',
                          style: TextStyle(
                            color: palette.foreground,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (service != null)
                    ReaderAudioPanel(
                      key: ValueKey(active.id),
                      service: service,
                      episodeId: active.id,
                      audio: live!,
                      engineFactory: ref.read(audioEngineFactoryProvider),
                      onPlayingChanged: (playing) {
                        if (_audioPanelOpen && _audioChapterId == active.id) {
                          _setAudioPlaying(playing);
                        }
                      },
                    )
                  else
                    ChapterAudio(
                      key: ValueKey(active.id),
                      media: audio!,
                      onPlayingChanged: (playing) {
                        if (_audioPanelOpen && _audioChapterId == active.id) {
                          _setAudioPlaying(playing);
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      _audioPanelOpen = false;
      _audioChapterId = null;
      _setAudioPlaying(false);
    }
  }

  void _setReaderMode(bool value) {
    _stopAutoScroll();
    if (composingComment) _closeComposer();
    if (continuous && !value) {
      _syncActiveChapterFromScroll();
      final active = readerChapters
          .where((item) => item.id == activeChapterId)
          .firstOrNull;
      if (active != null && active.id != widget.chapterId) {
        // Save while continuous geometry is still available, then resume the
        // visible chapter instead of jumping back to the route's first chapter.
        _prepareToLeave();
        store.preference('continuousReader', false);
        context.pushReplacement(
          ReaderRoutes.location(
            widget.mangaId,
            active.id,
            offline: widget.offline,
            returnTo: widget.returnTo,
          ),
        );
        return;
      }
    }
    store.preference('continuousReader', value);
    if (!mounted) return;
    setState(() {
      if (value) endCommentsVisible = false;
      if (!value) activeChapterId = chapter?.id;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _syncActiveChapterFromScroll(),
    );
  }

  Future<void> _showChapterPicker(
    MangaDetailPalette palette,
    List<ChapterSummary> chapters,
    ChapterSummary current,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .58),
    builder: (sheetContext) => _ReaderChapterPicker(
      palette: palette,
      chapters: chapters,
      current: current,
      onSelected: (item) {
        Navigator.pop(sheetContext);
        navigate(item);
      },
    ),
  );

  @override
  void dispose() {
    disposing = true;
    CommentSession.revision.removeListener(_refreshComments);
    MediaFocus.unregister(this);
    autoScroll?.dispose();
    debounce?.cancel();
    // Route removals can bypass Back. Keep that final position too, without
    // notifying Detail while Navigator is unmounting its children.
    if (!_leaving) {
      save(notify: false);
      unawaited(history?.flush());
    }
    scroll.dispose();
    transform.dispose();
    _commentFocus.dispose();
    WidgetsBinding.instance.removeObserver(this);
    if (immersive) _openReaders--;
    if (immersive && _openReaders == 0) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    // All app Back actions use the same Detail destination, including direct
    // Reader links with no preceding page in the Navigator.
    canPop: _scrollReturning || GoRouter.maybeOf(context) == null,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        _prepareToLeave();
      } else {
        _back();
      }
    },
    child: _buildReader(context),
  );

  Widget _buildReader(BuildContext context) {
    ref.watch(bookmarkedIdsProvider);
    final loader = ref.watch(catalogLoaderProvider);
    if (loader == null || widget.offline) {
      manga = ref.watch(catalogProvider).find(widget.mangaId);
    } else {
      final location = (seriesId: widget.mangaId, episodeId: widget.chapterId);
      final result = ref.watch(remoteEpisodeProvider(location));
      if (result.isLoading) return const CatalogLoadState();
      if (result.hasError) {
        return CatalogLoadState(
          error: result.error,
          onRetry: () {
            loader.retryEpisode(widget.mangaId, widget.chapterId);
            ref.invalidate(remoteEpisodeProvider(location));
          },
        );
      }
      ref.watch(catalogProvider);
      manga = loader.cachedDetail(widget.mangaId) ?? result.value;
    }
    chapter = manga?.chapters
        .where((c) => c.id == widget.chapterId)
        .firstOrNull;
    final c = chapter;
    if (c == null ||
        !c.readable ||
        c.pages.isEmpty ||
        c.pages.any((p) => p.aspectRatio <= 0 || !p.aspectRatio.isFinite) ||
        (widget.offline && !c.offline)) {
      return Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          title: const Text('Унших'),
        ),
        body: PageBody(
          children: [
            EmptyState(
              c?.readable == false ? 'Бүлэг түгжээтэй' : 'Унших зураг байхгүй',
              widget.offline
                  ? 'Энэ бүлэг төхөөрөмжид хадгалагдаагүй байна. Интернэтэд холбогдоод дахин нээнэ үү.'
                  : c?.readable == false
                  ? 'Энэ бүлгийг унших эрхээ манганы дэлгэрэнгүй хуудаснаас шалгана уу.'
                  : 'Бүлгийн зургийг ачаалж чадсангүй. Дахин нээх эсвэл өөр бүлэг сонгоно уу.',
              action: OutlinedButton(
                onPressed: _back,
                child: const Text('Буцах'),
              ),
            ),
          ],
        ),
      );
    }
    final ordered = [...manga!.chapters]
      ..sort((a, b) => a.number.compareTo(b.number));
    final routeChapterIndex = ordered.indexWhere((item) => item.id == c.id);
    readerChapters = [c];
    if (continuous) {
      for (final item in ordered.skip(routeChapterIndex + 1)) {
        if (!item.readable) break;
        if (item.pages.isEmpty ||
            item.pages.any(
              (p) => p.aspectRatio <= 0 || !p.aspectRatio.isFinite,
            ) ||
            (widget.offline && !item.offline)) {
          break;
        }
        readerChapters.add(item);
      }
    }
    final active =
        readerChapters
            .where((item) => item.id == activeChapterId)
            .firstOrNull ??
        c;
    final commentUser = readChatUser(ref, readCurrentUserId(ref));
    final commentAvatar =
        readProfileAvatarPath(ref, readCurrentUserId(ref)) ??
        commentUser?.avatarPath;
    audioService?.ensureChapter(active.id);
    final comments = ref.watch(commentsServiceProvider);
    if (comments != null) {
      // Cover notes come from the chapter on screen, then from the series.
      for (final id in {c.id, active.id}) {
        comments.ensureLoaded(CommentTarget.episode(id));
      }
      final shown = comments.peek(CommentTarget.episode(active.id));
      if (shown != null &&
          shown.status == CommentLoad.ready &&
          shown.comments.isEmpty) {
        comments.ensureLoaded(CommentTarget.series(widget.mangaId));
      }
    }
    final current = ordered.indexWhere((item) => item.id == active.id);
    final previous = current > 0 ? ordered[current - 1] : null;
    final next = current < ordered.length - 1 ? ordered[current + 1] : null;
    final lastReaderIndex = readerChapters.isEmpty
        ? routeChapterIndex
        : ordered.indexWhere((item) => item.id == readerChapters.last.id);
    final nextAfterContinuous =
        continuous && lastReaderIndex + 1 < ordered.length
        ? ordered[lastReaderIndex + 1]
        : null;
    _continuation = nextAfterContinuous;
    if (nextAfterContinuous != null && loader != null && !widget.offline) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeLoadContinuation(),
      );
    }
    const palette = MangaDetailPalette.reader;
    return Theme(
      data: palette.theme(Theme.of(context)),
      child: Builder(
        builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: palette.background,
          ),
          child: Scaffold(
            backgroundColor: palette.background,
            resizeToAvoidBottomInset: false,
            bottomNavigationBar: composingComment
                ? Padding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      8,
                      12,
                      MediaQuery.viewInsetsOf(context).bottom +
                          MediaQuery.paddingOf(context).bottom +
                          8,
                    ),
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 456),
                        child: comments != null
                            ? LiveCommentComposer(
                                service: comments,
                                target: CommentTarget.episode(
                                  _composerChapterId ?? active.id,
                                ),
                                replyTo: liveReplyTo,
                                editing: liveEditing,
                                autofocus: true,
                                focusNode: _commentFocus,
                                onClose: _closeComposer,
                                onSent: () {
                                  if (liveReplyTo != null ||
                                      liveEditing != null) {
                                    _closeComposer();
                                  } else {
                                    setState(() {});
                                  }
                                },
                                style: CommentSheetStyle(
                                  background: palette.background,
                                  surface: palette.background,
                                  accent: palette.accent,
                                  foreground: palette.foreground,
                                ),
                              )
                            : ThreadCommentComposer(
                                key: ValueKey(
                                  'compose:${_composerChapterId ?? active.id}:$replyTarget:${editingComment?.draftKey}',
                                ),
                                target:
                                    'chapter:${_composerChapterId ?? active.id}',
                                autofocus: true,
                                focusNode: _commentFocus,
                                replyKey: replyTarget,
                                author: commentUser?.name ?? 'Та',
                                avatarPath: commentAvatar,
                                authorId: readCurrentUserId(ref),
                                edit: editingComment,
                                onClose: editingComment == null
                                    ? _closeComposer
                                    : _closeEdit,
                                style: CommentSheetStyle(
                                  background: palette.background,
                                  surface: palette.background,
                                  accent: palette.accent,
                                  foreground: palette.foreground,
                                ),
                                onSent: () {
                                  if (editingComment != null) {
                                    _closeEdit();
                                  } else {
                                    setState(() {});
                                  }
                                },
                              ),
                      ),
                    ),
                  )
                : null,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth.clamp(
                    0.0,
                    _canvasMaxWidth,
                  );
                  restore(width);
                  return Stack(
                    children: [
                      Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent &&
                              event.scrollDelta.dy != 0) {
                            _upwardReturnIntent = event.scrollDelta.dy < 0;
                          }
                        },
                        onPointerDown: (event) {
                          _upwardReturnIntent = false;
                          _stopAutoScroll();
                          if (pointers.isEmpty) {
                            pointerStart = event.localPosition;
                            multiTouch = false;
                          }
                          pointers.add(event.pointer);
                          if (pointers.length > 1) multiTouch = true;
                        },
                        onPointerCancel: (event) =>
                            pointers.remove(event.pointer),
                        onPointerUp: (event) {
                          pointers.remove(event.pointer);
                          _onReaderScroll();
                          if (pointers.isNotEmpty ||
                              composingComment ||
                              multiTouch ||
                              zoom > 1.01 ||
                              pointerStart.dx < 32 ||
                              pointerStart.dx > constraints.maxWidth - 32) {
                            return;
                          }
                          final delta = event.localPosition - pointerStart;
                          if (delta.dx.abs() < 80 ||
                              delta.dx.abs() < delta.dy.abs() * 2) {
                            return;
                          }
                          if (delta.dx < 0 && next != null) {
                            navigate(next, start: true);
                          }
                          if (delta.dx > 0 && previous != null) {
                            navigate(previous);
                          }
                        },
                        child: GestureDetector(
                          onTap: () => setState(() => chrome = !chrome),
                          child: InteractiveViewer(
                            transformationController: transform,
                            minScale: 1,
                            maxScale: 3,
                            panEnabled: zoom > 1.01,
                            scaleEnabled: true,
                            onInteractionStart: (_) => _stopAutoScroll(),
                            onInteractionUpdate: (_) {
                              if (mounted) setState(() {});
                            },
                            child: Center(
                              child: SizedBox(
                                width: width,
                                child: NotificationListener<ScrollNotification>(
                                  onNotification: _readerScrollNotification,
                                  child: ListView(
                                    controller: scroll,
                                    // A cropped Detail tail can reach the reading line
                                    // even near the end. Preserve that initial anchor;
                                    // don't let the smaller Reader footer clamp it back.
                                    padding: widget.handoff == null
                                        ? null
                                        : EdgeInsets.only(
                                            bottom: constraints.maxHeight,
                                          ),
                                    physics: zoom > 1.01
                                        ? const NeverScrollableScrollPhysics()
                                        : null,
                                    children: [
                                      for (
                                        var sectionIndex = 0;
                                        sectionIndex < readerChapters.length;
                                        sectionIndex++
                                      ) ...[
                                        if (sectionIndex > 0)
                                          ReaderChapterTransition(
                                            next: readerChapters[sectionIndex],
                                            palette: palette,
                                          ),
                                        _coverPanel(
                                          readerChapters[sectionIndex],
                                          palette,
                                          comments,
                                        ),
                                        for (
                                          var i = 0;
                                          i <
                                              readerChapters[sectionIndex]
                                                  .pages
                                                  .length;
                                          i++
                                        )
                                          ReaderPanel(
                                            onDoubleTapFavourite: () =>
                                                _likeChapter(
                                                  readerChapters[sectionIndex],
                                                ),
                                            key: ValueKey(
                                              readerChapters[sectionIndex]
                                                  .pages[i]
                                                  .id,
                                            ),
                                            page: readerChapters[sectionIndex]
                                                .pages[i],
                                            chapterNumber:
                                                readerChapters[sectionIndex]
                                                    .number,
                                            reveal: widget.handoff == null,
                                          ),
                                      ],
                                      if (continuous &&
                                          readerChapters.isNotEmpty)
                                        ReaderChapterTransition(
                                          next: nextAfterContinuous,
                                          palette: palette,
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Column(
                                          children: [
                                            if (!continuous)
                                              Column(
                                                children: [
                                                  _chapterNavigation(
                                                    palette,
                                                    previous,
                                                    next,
                                                  ),
                                                  const SizedBox(height: 26),
                                                  ReaderChapterComments(
                                                    manga: manga!,
                                                    chapter: active,
                                                    palette: palette,
                                                    showEntry:
                                                        !composingComment,
                                                    onCompose: () => _compose(
                                                      chapterId: active.id,
                                                    ),
                                                    onReply: (key) =>
                                                        _compose(reply: key),
                                                    onEdit: _editComment,
                                                    currentUserId:
                                                        readCurrentUserId(ref),
                                                    service: comments,
                                                    onLiveReply: (comment) =>
                                                        _liveCompose(
                                                          reply: comment,
                                                        ),
                                                    onLiveEdit: (comment) =>
                                                        _liveCompose(
                                                          edit: comment,
                                                        ),
                                                  ),
                                                ],
                                              )
                                            else if (nextAfterContinuous !=
                                                null) ...[
                                              if (_loadingContinuation ==
                                                  nextAfterContinuous.id)
                                                const Padding(
                                                  padding: EdgeInsets.all(24),
                                                  child: Column(
                                                    children: [
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                      SizedBox(height: 12),
                                                      Text(
                                                        'Дараагийн бүлгийг ачаалж байна…',
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              else
                                                OutlinedButton.icon(
                                                  icon: const Icon(
                                                    Icons.chevron_right_rounded,
                                                  ),
                                                  label: Text(
                                                    'Бүлэг ${nextAfterContinuous.numberLabel} рүү үргэлжлүүлэх',
                                                  ),
                                                  onPressed:
                                                      loader != null &&
                                                          !widget.offline &&
                                                          nextAfterContinuous
                                                              .readable &&
                                                          nextAfterContinuous
                                                              .requiresAccessCheck
                                                      ? () => unawaited(
                                                          _loadContinuation(
                                                            nextAfterContinuous,
                                                            retry:
                                                                _failedContinuation ==
                                                                nextAfterContinuous
                                                                    .id,
                                                          ),
                                                        )
                                                      : () => navigate(
                                                          nextAfterContinuous,
                                                          start: true,
                                                        ),
                                                ),
                                              if (_failedContinuation ==
                                                      nextAfterContinuous.id &&
                                                  _continuationFailure !=
                                                      null) ...[
                                                const SizedBox(height: 12),
                                                Text(
                                                  _continuationFailure!.message,
                                                  textAlign: TextAlign.center,
                                                ),
                                                TextButton(
                                                  onPressed: () => unawaited(
                                                    _loadContinuation(
                                                      nextAfterContinuous,
                                                      retry: true,
                                                    ),
                                                  ),
                                                  child: const Text(
                                                    'Дахин оролдох',
                                                  ),
                                                ),
                                              ],
                                            ],
                                            const SizedBox(height: 72),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      ReaderChrome(
                        visible: chrome,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: AnimatedBuilder(
                            animation: scroll,
                            builder: (context, _) {
                              return Material(
                                color: Colors.transparent,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: _canvasMaxWidth,
                                      constraints: const BoxConstraints(
                                        minHeight: 48,
                                      ),
                                      color: ReaderOptionsMenu.backgroundColor,
                                      child: Row(
                                        children: [
                                          _ReaderToolbarButton(
                                            tooltip: 'Буцах',
                                            asset: AppIconAssets.arrowLeft,
                                            color: Colors.white,
                                            onPressed: _back,
                                          ),
                                          Expanded(
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 6,
                                                  ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    active.title
                                                                ?.trim()
                                                                .isNotEmpty ==
                                                            true
                                                        ? active.title!
                                                        : manga!.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Бүлэг ${active.numberLabel}',
                                                    maxLines: 1,
                                                    style: const TextStyle(
                                                      color: Color(0xB3FFFFFF),
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          _audioButton(palette, active),
                                          ReaderOptionsMenu(
                                            key: _optionsMenuKey,
                                            palette: palette,
                                            iconColor: Colors.white,
                                            continuous: continuous,
                                            showBackgroundAudio: false,
                                            showAutoScrollSpeed: true,
                                            onOpened: _stopAutoScroll,
                                            onSelected: (action) {
                                              switch (action) {
                                                case ReaderMenuAction
                                                    .autoScrollSpeed:
                                                  _showScrollSpeed(palette);
                                                  break;
                                                case ReaderMenuAction.single:
                                                  _setReaderMode(false);
                                                  break;
                                                case ReaderMenuAction
                                                    .continuous:
                                                  _setReaderMode(true);
                                                  break;
                                                case ReaderMenuAction
                                                    .backgroundAudio:
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            'Дууны тохиргоо удахгүй нэмэгдэнэ.',
                                                          ),
                                                        ),
                                                      );
                                                  break;
                                              }
                                            },
                                          ),
                                          const SizedBox(width: 4),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      ReaderChrome(
                        visible:
                            chrome && !composingComment && !endCommentsVisible,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: _bottomControls(
                              palette,
                              active,
                              ordered,
                              previous,
                              next,
                              comments,
                              loader,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderToolbarButton extends StatelessWidget {
  const _ReaderToolbarButton({
    super.key,
    required this.tooltip,
    this.icon,
    this.asset,
    this.muted = false,
    required this.color,
    required this.onPressed,
  }) : assert(icon != null || asset != null);

  final String tooltip;
  final IconData? icon;
  final String? asset;
  final bool muted;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      backgroundColor: Colors.transparent,
    ),
    icon: asset == null
        ? Icon(
            icon,
            color: color,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 8)],
          )
        : AppSvgIcon(
            muted && asset == AppIconAssets.volume
                ? AppIconAssets.volumeOff
                : asset!,
            color: color,
            size: 21,
          ),
  );
}

class _ReaderCompactAction extends StatelessWidget {
  const _ReaderCompactAction({
    required this.tooltip,
    required this.onPressed,
    required this.child,
    this.selected,
    this.selectedColor,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget child;
  final bool? selected;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) => IconButton(
    isSelected: selected,
    style: selected == true
        ? IconButton.styleFrom(
            backgroundColor: selectedColor?.withValues(alpha: .16),
            side: BorderSide(
              color: selectedColor?.withValues(alpha: .35) ?? Colors.white24,
            ),
          )
        : null,
    tooltip: tooltip,
    onPressed: onPressed,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    padding: EdgeInsets.zero,
    disabledColor: Colors.white24,
    icon: Opacity(opacity: onPressed == null ? .28 : 1, child: child),
  );
}

class _ReaderCommentAction extends StatelessWidget {
  const _ReaderCommentAction({required this.count, required this.onPressed});
  final String? count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: count == null
        ? 'Сэтгэгдэл нээх'
        : 'Сэтгэгдэл нээх, $count сэтгэгдэл',
    child: Tooltip(
      message: 'Сэтгэгдэл нээх',
      child: InkWell(
        key: const ValueKey('reader-comment-action'),
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppSvgIcon(
                    AppIconAssets.messageSquare,
                    color: Colors.white,
                    size: 20,
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 3),
                    Text(
                      count!,
                      key: const ValueKey('reader-comment-count'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _QuickChapterComposer extends StatefulWidget {
  const _QuickChapterComposer({
    required this.target,
    required this.chapterLabel,
    required this.palette,
  });

  final String target, chapterLabel;
  final MangaDetailPalette palette;

  @override
  State<_QuickChapterComposer> createState() => _QuickChapterComposerState();
}

class _QuickChapterComposerState extends State<_QuickChapterComposer> {
  late final controller = TextEditingController(
    text: CommentSession.drafts[widget.target],
  );

  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
  }

  void _changed() {
    if (controller.text.isEmpty) {
      CommentSession.drafts.remove(widget.target);
    } else {
      CommentSession.drafts[widget.target] = controller.text;
    }
    if (mounted) setState(() {});
  }

  void _send() {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    CommentSession.threads
        .putIfAbsent(widget.target, () => <LocalComment>[])
        .add(LocalComment(text, false));
    CommentSession.drafts.remove(widget.target);
    Navigator.pop(context, true);
  }

  @override
  void dispose() {
    controller
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: motion(context, 160),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: widget.palette.surface.withValues(alpha: .96),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              12,
              10,
              MediaQuery.paddingOf(context).bottom + 12,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: widget.palette.foreground.withValues(alpha: .08),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    'Т',
                    style: TextStyle(
                      color: widget.palette.foreground.withValues(alpha: .68),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    style: TextStyle(
                      color: widget.palette.foreground,
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      hintText: '${widget.chapterLabel}-т хариу бичих…',
                      hintStyle: TextStyle(
                        color: widget.palette.foreground.withValues(alpha: .42),
                      ),
                      counterText: '',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 7),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Илгээх',
                  onPressed: controller.text.trim().isEmpty ? null : _send,
                  icon: Icon(
                    Icons.arrow_upward_rounded,
                    color: controller.text.trim().isEmpty
                        ? widget.palette.foreground.withValues(alpha: .24)
                        : widget.palette.foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ReaderChrome extends StatelessWidget {
  const ReaderChrome({super.key, required this.visible, required this.child});
  final bool visible;
  final Widget child;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: ExcludeSemantics(
      excluding: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: motion(context, 150),
        child: child,
      ),
    ),
  );
}

class _ReaderChapterPicker extends StatelessWidget {
  const _ReaderChapterPicker({
    required this.palette,
    required this.chapters,
    required this.current,
    required this.onSelected,
  });

  final MangaDetailPalette palette;
  final List<ChapterSummary> chapters;
  final ChapterSummary current;
  final ValueChanged<ChapterSummary> onSelected;

  @override
  Widget build(BuildContext context) => _ReaderSheetFrame(
    palette: palette,
    maxHeightFactor: .78,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Бүлэг сонгох',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 14),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: chapters.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = chapters[index];
              final selected = item.id == current.id;
              return Material(
                color: selected
                    ? palette.accent.withValues(alpha: .13)
                    : palette.foreground.withValues(alpha: .045),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onSelected(item),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? palette.accent.withValues(alpha: .72)
                            : palette.foreground.withValues(alpha: .07),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            readerChapterLabel(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.foreground,
                              fontSize: 14,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (!item.readable)
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 19,
                            color: palette.foreground.withValues(alpha: .52),
                          )
                        else if (selected)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: palette.accent,
                          )
                        else
                          Icon(
                            Icons.chevron_right_rounded,
                            color: palette.foreground.withValues(alpha: .35),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _ReaderSheetFrame extends StatelessWidget {
  const _ReaderSheetFrame({
    required this.palette,
    required this.child,
    this.maxHeightFactor = .68,
  });

  final MangaDetailPalette palette;
  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
        ),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(color: palette.foreground.withValues(alpha: .08)),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 28,
              offset: Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: palette.foreground.withValues(alpha: .72),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 20),
            Flexible(child: child),
          ],
        ),
      ),
    ),
  );
}
