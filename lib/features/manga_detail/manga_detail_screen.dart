import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/widgets/catalog_load_state.dart';
import '../../core/comments/comment_models.dart';
import '../../core/comments/comment_sheet.dart';
import '../../core/comments/comments_service.dart';
import '../../core/comments/live_comments.dart';
import '../../core/history/reading_history_sync.dart';
import '../../core/local_state.dart';
import '../../core/network/api_failure.dart';
import '../../core/widgets.dart';
import '../../core/reader/reader_options_menu.dart';
import '../../core/reader/reader_scroll_controller.dart';
import '../reader/reader_navigation.dart';
import '../reader/reader_routes.dart';
import '../../core/theme/manga_detail_theme.dart';
import 'widgets/chapter_collection.dart';
import 'widgets/featured_video_card.dart';
import 'widgets/inline_chapter_reader.dart';
import 'widgets/manga_detail_hero.dart';
import '../chat/chat_navigation.dart';
import '../profile/profile_navigation.dart';

enum _DetailTab { details, chapters, information, comments }

class MangaDetailScreen extends ConsumerStatefulWidget {
  const MangaDetailScreen({
    super.key,
    required this.id,
    this.heroTag,
    this.openComments = false,
  });

  final String id;
  final String? heroTag;
  final bool openComments;

  @override
  ConsumerState<MangaDetailScreen> createState() => _DetailState();
}

class _DetailState extends ConsumerState<MangaDetailScreen> {
  final scrollController = ReaderScrollController();
  final _headerVisibility = ValueNotifier<double>(1);
  final commentFocus = FocusNode();
  final _commentsEntryKey = GlobalKey();
  bool _pendingCommentsEntry = false, _commentsEntryScheduled = false;
  String? replyKey, replyAuthor;
  CommentEdit? editingComment;

  /// Server comments being answered or edited; only used with live comments.
  ApiComment? liveReplyTo, liveEditing;
  @override
  void initState() {
    super.initState();
    tab = widget.openComments ? _DetailTab.comments : _DetailTab.details;
    _pendingCommentsEntry = widget.openComments;
    CommentSession.revision.addListener(_sessionChanged);
  }

  @override
  void didUpdateWidget(covariant MangaDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.openComments != widget.openComments) {
      commentFocus.unfocus();
      replyKey = replyAuthor = null;
      editingComment = null;
      liveReplyTo = liveEditing = null;
      tab = widget.openComments ? _DetailTab.comments : _DetailTab.details;
      _pendingCommentsEntry = widget.openComments;
      _headerVisibility.value = 1;
    }
  }

  void _scheduleCommentsEntry() {
    if (!_pendingCommentsEntry || _commentsEntryScheduled) return;
    _commentsEntryScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _commentsEntryScheduled = false;
      if (!mounted ||
          !_pendingCommentsEntry ||
          tab != _DetailTab.comments ||
          ModalRoute.isCurrentOf(context) == false ||
          !scrollController.hasClients) {
        return;
      }
      final target = _commentsEntryKey.currentContext?.findRenderObject();
      if (target is! RenderBox ||
          !target.hasSize ||
          !scrollController.position.hasContentDimensions) {
        return;
      }
      // The viewport accounts for the pinned toolbar and tab bar. Resolve once,
      // after layout, so later palette/session updates never move the reader.
      final offset = RenderAbstractViewport.of(target)
          .getOffsetToReveal(target, 0)
          .offset;
      _pendingCommentsEntry = false;
      scrollController.jumpTo(
        offset
            .clamp(
              scrollController.position.minScrollExtent,
              scrollController.position.maxScrollExtent,
            )
            .toDouble(),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _sessionChanged() {
    if (!mounted) return;
    setState(() {
      if (editingComment != null && !editingComment!.exists) {
        editingComment = null;
      }
    });
  }

  void _edit(CommentEdit edit) {
    setState(() => editingComment = edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tab == _DetailTab.comments) commentFocus.requestFocus();
    });
  }

  void _closeEdit() {
    commentFocus.unfocus();
    setState(() => editingComment = null);
  }

  void _reply(String key, String author) {
    setState(() {
      replyKey = key;
      replyAuthor = author;
      editingComment = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tab == _DetailTab.comments) commentFocus.requestFocus();
    });
  }

  void _clearReply() {
    commentFocus.unfocus();
    setState(() {
      replyKey = null;
      replyAuthor = null;
    });
  }

  void _liveCompose({ApiComment? reply, ApiComment? edit}) {
    setState(() {
      liveReplyTo = reply;
      liveEditing = edit;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tab == _DetailTab.comments) commentFocus.requestFocus();
    });
  }

  void _closeLiveComposer() {
    commentFocus.unfocus();
    setState(() => liveReplyTo = liveEditing = null);
  }

  bool expanded = false, reversed = true;
  ChapterViewMode viewMode = ChapterViewMode.grid;
  _DetailTab tab = _DetailTab.details;

  @override
  void dispose() {
    CommentSession.revision.removeListener(_sessionChanged);
    _headerVisibility.dispose();
    commentFocus.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loader = ref.watch(catalogLoaderProvider);
    MangaDetailData? fetched;
    if (loader == null) {
      fetched = ref.watch(catalogProvider).find(widget.id);
    } else {
      final result = ref.watch(remoteMangaDetailProvider(widget.id));
      if (result.isLoading) return const CatalogLoadState();
      if (result.hasError) {
        return CatalogLoadState(
          error: result.error,
          onRetry: () {
            loader.retryDetail(widget.id);
            ref.invalidate(remoteMangaDetailProvider(widget.id));
          },
        );
      }
      // A Reader visit can populate pages after this detail future completed.
      ref.watch(catalogProvider);
      fetched = loader.cachedDetail(widget.id) ?? result.value;
    }
    final manga = fetched;
    if (manga == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Манга')),
        body: const EmptyState(
          'Мэдээлэл нэмэгдээгүй',
          'Нийлүүлсэн manga мэдээлэл, cover болон бүлгүүд энд харагдана.',
        ),
      );
    }
    final store = ref.watch(localStateProvider);
    ref.watch(bookmarkedIdsProvider);
    final comments = ref.watch(commentsServiceProvider);
    final history = ref.watch(readingHistoryProvider);
    return FutureBuilder<MangaDetailPalette>(
      future: DetailPaletteLoader.load(manga),
      builder: (context, snapshot) {
        final palette =
            snapshot.data ??
            const MangaDetailPalette(
              background: Color(0xFF020617),
              surface: Color(0xFF0F172A),
              accent: Color(0xFFC5A059),
              foreground: Colors.white,
            );
        return ListenableBuilder(
          listenable: Listenable.merge([store, ?history]),
          builder: (context, _) =>
              _detail(context, manga, store, palette, comments, history),
        );
      },
    );
  }

  Widget _detail(
    BuildContext context,
    MangaDetailData manga,
    LocalState store,
    MangaDetailPalette palette,
    CommentsService? comments,
    ReadingHistorySync? history,
  ) {
    final sorted = [...manga.chapters]
      ..sort((a, b) => a.number.compareTo(b.number));
    // Where the account stopped on another device. It only fills in when this
    // device has no position of its own for the series.
    final remote = history?.remoteCheckpointFor(manga.id);
    final remoteCheckpoint =
        remote != null && manga.chapters.any((c) => c.id == remote.chapterId)
        ? remote
        : null;
    final commentUser = readChatUser(ref, readCurrentUserId(ref));
    final commentAvatar =
        readProfileAvatarPath(ref, readCurrentUserId(ref)) ??
        commentUser?.avatarPath;
    final chapters = reversed ? sorted.reversed.toList() : sorted;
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
            backgroundColor: Colors.black,
            resizeToAvoidBottomInset: false,
            bottomNavigationBar: tab == _DetailTab.comments
                ? ColoredBox(
                    color: palette.background,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        8,
                        12,
                        MediaQuery.viewInsetsOf(context).bottom +
                            MediaQuery.paddingOf(context).bottom +
                            10,
                      ),
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 456),
                          child: comments != null
                              ? LiveCommentComposer(
                                  service: comments,
                                  target: CommentTarget.series(manga.id),
                                  replyTo: liveReplyTo,
                                  editing: liveEditing,
                                  focusNode: commentFocus,
                                  onClose: _closeLiveComposer,
                                  onSent: () {
                                    if (liveReplyTo != null ||
                                        liveEditing != null) {
                                      _closeLiveComposer();
                                    } else {
                                      setState(() {});
                                    }
                                  },
                                  style: CommentSheetStyle(
                                    background: palette.background,
                                    surface: palette.surface,
                                    accent: palette.accent,
                                    foreground: palette.foreground,
                                  ),
                                )
                              : ThreadCommentComposer(
                                  key: ValueKey(
                                    'detail-compose:${manga.id}:$replyKey:${editingComment?.draftKey}',
                                  ),
                                  target: 'manga:${manga.id}',
                                  replyKey: replyKey,
                                  replyAuthor: replyAuthor,
                                  author: commentUser?.name ?? 'Та',
                                  avatarPath: commentAvatar,
                                  authorId: readCurrentUserId(ref),
                                  edit: editingComment,
                                  focusNode: commentFocus,
                                  onClose: editingComment == null
                                      ? _clearReply
                                      : _closeEdit,
                                  style: CommentSheetStyle(
                                    background: palette.background,
                                    surface: palette.surface,
                                    accent: palette.accent,
                                    foreground: palette.foreground,
                                  ),
                                  onSent: () {
                                    if (editingComment != null) {
                                      _closeEdit();
                                    } else if (replyKey != null) {
                                      _clearReply();
                                    } else {
                                      setState(() {});
                                    }
                                  },
                                ),
                        ),
                      ),
                    ),
                  )
                : null,
            body: SafeArea(
              top: false,
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ColoredBox(
                    color: palette.background,
                    child: Stack(
                      children: [
                        CustomScrollView(
                          controller: scrollController,
                          slivers: [
                            MangaDetailHero(
                              headerVisibility: _headerVisibility,
                              manga: manga,
                              palette: palette,
                              scrollController: scrollController,
                              onBack: () {
                                if (context.canPop()) context.pop();
                              },
                              favourite: isAccountBookmarked(ref, manga.id),
                              onFavourite: () {
                                toggleAccountBookmark(context, ref, manga.id);
                                HapticFeedback.selectionClick();
                              },
                              continuousReader:
                                  store.preferences['continuousReader'] ??
                                  false,
                              onReaderOptionSelected: (action) {
                                switch (action) {
                                  case ReaderMenuAction.autoScrollSpeed:
                                    break;
                                  case ReaderMenuAction.single:
                                    store.preference('continuousReader', false);
                                    break;
                                  case ReaderMenuAction.continuous:
                                    store.preference('continuousReader', true);
                                    break;
                                  case ReaderMenuAction.backgroundAudio:
                                    ScaffoldMessenger.of(context).showSnackBar(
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
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: _TabHeaderDelegate(
                                extent: MediaQuery.textScalerOf(context)
                                    .scale(40),
                                palette: palette,
                                selected: tab,
                                headerVisibility: _headerVisibility,
                                onSelected: (value) {
                                  _headerVisibility.value = 1;
                                  commentFocus.unfocus();
                                  setState(() {
                                    _pendingCommentsEntry = false;
                                    tab = value;
                                    replyKey = null;
                                    replyAuthor = null;
                                    editingComment = null;
                                    liveReplyTo = liveEditing = null;
                                  });
                                },
                              ),
                            ),
                            ...switch (tab) {
                              _DetailTab.details => [
                                SliverToBoxAdapter(
                                  child: _DetailsTab(
                                    manga: manga,
                                    palette: palette,
                                    store: store,
                                    remoteCheckpoint: remoteCheckpoint,
                                    scrollController: scrollController,
                                    onHeaderVisibilityChanged: (value) {
                                      if (mounted &&
                                          tab == _DetailTab.details) {
                                        _headerVisibility.value = value;
                                      }
                                    },
                                  ),
                                ),
                              ],
                              _DetailTab.chapters => [
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      12,
                                      MediaQuery.textScalerOf(context)
                                              .scale(56) +
                                          24,
                                    ),
                                    child: Column(
                                      children: [
                                        _ChapterHeader(
                                          count: manga.chapters.length,
                                          palette: palette,
                                          reversed: reversed,
                                          mode: viewMode,
                                          onReverse: () => setState(
                                            () => reversed = !reversed,
                                          ),
                                          onMode: (mode) =>
                                              setState(() => viewMode = mode),
                                        ),
                                        const SizedBox(height: 16),
                                        ChapterCollection(
                                          manga: manga,
                                          chapters: chapters,
                                          palette: palette,
                                          checkpoint:
                                              store.latest(manga.id) ??
                                              remoteCheckpoint,
                                          mode: viewMode,
                                          onOpen: (chapter) => openReader(
                                            context,
                                            manga,
                                            chapter,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              _DetailTab.information => [
                                SliverToBoxAdapter(
                                  child: _InformationTab(
                                    manga: manga,
                                    palette: palette,
                                  ),
                                ),
                              ],

                              _DetailTab.comments => [
                                SliverLayoutBuilder(
                                  builder: (context, constraints) {
                                    _scheduleCommentsEntry();
                                    final pinnedExtent =
                                        MediaQuery.paddingOf(context).top +
                                        48 +
                                        MediaQuery.textScalerOf(context)
                                            .scale(40);
                                    return SliverToBoxAdapter(
                                      child: ConstrainedBox(
                                        key: _commentsEntryKey,
                                        constraints: BoxConstraints(
                                          minHeight: widget.openComments
                                              ? (constraints.viewportMainAxisExtent -
                                                        pinnedExtent)
                                                    .clamp(0.0, double.infinity)
                                                    .toDouble()
                                              : 0,
                                        ),
                                        child: _CommentsTab(
                                          manga: manga,
                                          palette: palette,
                                          onReply: _reply,
                                          onEdit: _edit,
                                          currentUserId: readCurrentUserId(ref),
                                          service: comments,
                                          onLiveReply: (comment) =>
                                              _liveCompose(reply: comment),
                                          onLiveEdit: (comment) =>
                                              _liveCompose(edit: comment),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            },
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height:
                                    MediaQuery.paddingOf(context).bottom + 32,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailsTab extends ConsumerStatefulWidget {
  const _DetailsTab({
    required this.manga,
    required this.palette,
    required this.store,
    required this.scrollController,
    this.remoteCheckpoint,
    this.onHeaderVisibilityChanged,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;
  final LocalState store;

  /// The account's position from another device, used when this one has none.
  final ReadingCheckpoint? remoteCheckpoint;
  final ScrollController scrollController;
  final ValueChanged<double>? onHeaderVisibilityChanged;

  @override
  ConsumerState<_DetailsTab> createState() => _DetailsTabState();
}

class _DetailsTabState extends ConsumerState<_DetailsTab> {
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
  void didUpdateWidget(covariant _DetailsTab oldWidget) {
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
        const SizedBox(height: 12),
        if (latest != null && checkpointChapter == null)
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

class _InformationTab extends StatelessWidget {
  const _InformationTab({required this.manga, required this.palette});

  final MangaDetailData manga;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) {
    final team = <(String, String?)>[
      ('Зохиолч', manga.author),
      ('Зураг', manga.artist),
      ('Орчуулагч', manga.translator),
      ('Редактор', manga.editor),
      ('Өрөгч', manga.typesetter),
      ('Нийтлэгч', manga.publisher),
    ].where((entry) => entry.$2?.trim().isNotEmpty == true).toList();
    final facts = <(String, String?)>[
      ('Төлөв', manga.status),
      ('Унших эрх', manga.accessLabel),
      ('Гарах хуваарь', manga.releaseSchedule),
    ].where((entry) => entry.$2?.trim().isNotEmpty == true).toList();
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        label,
        style: TextStyle(
          color: palette.textOn(palette.background, opacity: .55),
          fontSize: 12,
          height: 1.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Divider(
        height: 1,
        color: palette.foreground.withValues(alpha: .1),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 32,
            runSpacing: 18,
            children: [
              for (final statistic in <(String, String)>[
                ('Бүлэг', '${manga.chapters.length}'),
                if (manga.views?.trim().isNotEmpty == true)
                  ('Үзэлт', manga.views!),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      statistic.$2,
                      style: TextStyle(
                        color: palette.foreground,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      statistic.$1,
                      style: TextStyle(
                        color: palette.textOn(palette.background, opacity: .55),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          divider(),
          heading('Товч агуулга'),
          Text(
            manga.description?.trim().isNotEmpty == true
                ? manga.description!
                : 'Тайлбар оруулаагүй байна.',
            style: TextStyle(
              color: palette.textOn(palette.background, opacity: .82),
              fontSize: 14,
              height: 1.75,
            ),
          ),
          if (manga.genres.isNotEmpty) ...[
            divider(),
            heading('Жанр'),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final genre in manga.genres.toSet())
                  Text(
                    genre,
                    style: TextStyle(
                      color: palette.textOn(palette.background),
                      fontSize: 13,
                      height: 1.6,
                    ),
                  ),
              ],
            ),
          ],
          if (facts.isNotEmpty) ...[
            divider(),
            heading('Цувралын дэлгэрэнгүй'),
            for (final fact in facts) _InfoRow(fact.$1, fact.$2, palette),
          ],
          if (team.isNotEmpty) ...[
            divider(),
            heading('Бүтээлийн баг'),
            for (final member in team) _InfoRow(member.$1, member.$2, palette),
          ],
          if (manga.informationKeywords.isNotEmpty) ...[
            divider(),
            heading('Түлхүүр үг'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final keyword in manga.informationKeywords)
                  _InformationKeyword(keyword: keyword, palette: palette),
              ],
            ),
          ],
          if (manga.featuredVideo case final video?) ...[
            const SizedBox(height: 24),
            FeaturedVideoCard(video: video, palette: palette),
          ],
        ],
      ),
    );
  }
}

class _CommentsTab extends StatefulWidget {
  const _CommentsTab({
    required this.manga,
    required this.palette,
    required this.onReply,
    required this.onEdit,
    required this.currentUserId,
    this.service,
    this.onLiveReply,
    this.onLiveEdit,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;
  final void Function(String key, String author) onReply;
  final ValueChanged<CommentEdit> onEdit;
  final String currentUserId;

  /// When set, comments come from the server instead of this session.
  final CommentsService? service;
  final ValueChanged<ApiComment>? onLiveReply, onLiveEdit;

  @override
  State<_CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends State<_CommentsTab> {
  @override
  void initState() {
    super.initState();
    CommentSession.revision.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CommentSession.revision.removeListener(_refresh);
    super.dispose();
  }

  CommentSheetStyle get commentStyle => CommentSheetStyle(
    background: widget.palette.background,
    surface: widget.palette.surface,
    accent: widget.palette.accent,
    foreground: widget.palette.foreground,
  );

  String _date(DateTime value) =>
      '${value.year}.${value.month.toString().padLeft(2, '0')}.${value.day.toString().padLeft(2, '0')}';

  String? _avatar(String author) => switch (author) {
    'Саруул' => 'assets/images/comments/saruul.jpg',
    'Номин' => 'assets/images/comments/nomin.jpg',
    'Ану' => 'assets/images/comments/anu.jpg',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    if (widget.service case final service?) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        child: LiveCommentsSection(
          service: service,
          target: CommentTarget.series(widget.manga.id),
          style: commentStyle,
          countBesideTitle: true,
          emptyState: _CommentsEmptyState(palette: widget.palette),
          onReply: widget.onLiveReply ?? (_) {},
          onEdit: widget.onLiveEdit ?? (_) {},
        ),
      );
    }
    final target = 'manga:${widget.manga.id}';
    final local = CommentSession.threads[target] ?? const <LocalComment>[];
    final seeded = [...widget.manga.comments]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final total = seeded.length + local.length;
    final seededCards = [
      for (final comment in seeded)
        CommentFeedCard(
          key: ValueKey('seed:${comment.author}:${comment.createdAt}'),
          author: comment.author,
          text: comment.text,
          dateLabel: _date(comment.createdAt),
          chapterLabel: comment.chapterLabel,
          likes: comment.likes,
          dislikes: comment.dislikes,
          replies: comment.replies,
          replyItems: comment.replyItems,
          avatarAsset: _avatar(comment.author),
          interactionKey:
              'manga:${widget.manga.id}:${comment.author}:${comment.createdAt.millisecondsSinceEpoch}',
          interactive: true,
          onReply: (key) => widget.onReply(key, comment.author),
          onEdit: widget.onEdit,
          currentUserId: widget.currentUserId,
          style: commentStyle,
        ),
    ];
    final localCards = [
      for (var i = local.length - 1; i >= 0; i--)
        CommentFeedCard(
          key: ValueKey(CommentSession.commentKey(target, local[i])),
          author: local[i].author ?? 'Та',
          avatarAsset: local[i].avatarPath,
          text: local[i].text,
          dateLabel: 'Дөнгөж сая',
          spoiler: local[i].spoiler,
          showMetrics: false,
          interactionKey: CommentSession.commentKey(target, local[i]),
          onReply: (key) => widget.onReply(key, local[i].author ?? 'Та'),
          localComment: local[i],
          commentTarget: target,
          currentUserId: widget.currentUserId,
          onEdit: widget.onEdit,
          interactive: true,
          style: commentStyle,
        ),
    ];
    final cards = [...localCards, ...seededCards];
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Сэтгэгдэл',
                style: TextStyle(
                  color: widget.palette.foreground,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              CommentCountBadge(label: '$total', style: commentStyle),
            ],
          ),
          const SizedBox(height: 14),
          if (cards.isEmpty)
            _CommentsEmptyState(palette: widget.palette)
          else
            Column(
              children: [
                for (var i = 0; i < cards.length; i++) ...[cards[i]],
              ],
            ),
        ],
      ),
    );
  }
}

class _CommentsEmptyState extends StatelessWidget {
  const _CommentsEmptyState({required this.palette});

  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
    child: Text(
      'Одоогоор коммент байхгүй байна. Та анхны комментийг үлдээгээрэй!',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: palette.textOn(palette.background, opacity: .65),
        fontSize: 14,
        height: 1.6,
      ),
    ),
  );
}

class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({
    required this.count,
    required this.palette,
    required this.reversed,
    required this.mode,
    required this.onReverse,
    required this.onMode,
  });

  final int count;
  final MangaDetailPalette palette;
  final bool reversed;
  final ChapterViewMode mode;
  final VoidCallback onReverse;
  final ValueChanged<ChapterViewMode> onMode;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'БҮЛГҮҮД $count',
          style: TextStyle(
            color: palette.foreground,
            fontSize: 19,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      IconButton(
        tooltip: 'Эрэмбэлэх',
        isSelected: reversed,
        style: _controlStyle,
        onPressed: onReverse,
        icon: const Icon(Icons.swap_vert),
      ),
      const SizedBox(width: 6),
      IconButton(
        style: _controlStyle,
        tooltip: mode == ChapterViewMode.grid ? 'Жагсаалт' : '3 баганатай',
        onPressed: () => onMode(
          mode == ChapterViewMode.grid
              ? ChapterViewMode.list
              : ChapterViewMode.grid,
        ),
        icon: Icon(
          mode == ChapterViewMode.grid
              ? Icons.format_list_bulleted
              : Icons.grid_view_outlined,
        ),
      ),
    ],
  );

  ButtonStyle get _controlStyle => IconButton.styleFrom(
    minimumSize: const Size(32, 32),
    maximumSize: const Size(32, 32),
    padding: const EdgeInsets.all(6),
    iconSize: 18,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    shape: const CircleBorder(),
    side: BorderSide(color: palette.foreground.withValues(alpha: .15)),
    backgroundColor: palette.foreground.withValues(alpha: .035),
    foregroundColor: palette.foreground,
  );
}

class _TabHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _TabHeaderDelegate({
    required this.extent,
    required this.palette,
    required this.selected,
    required this.onSelected,
    this.headerVisibility,
  });

  final double extent;
  final MangaDetailPalette palette;
  final _DetailTab selected;
  final ValueChanged<_DetailTab> onSelected;
  final ValueListenable<double>? headerVisibility;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    const labels = {
      _DetailTab.details: 'Үргэлжлүүлэх',
      _DetailTab.chapters: 'Бүлгүүд',
      _DetailTab.information: 'Мэдээлэл',
      _DetailTab.comments: 'Сэтгэгдэл',
    };
    final tabs = Material(
      color: palette.background,
      child: Row(
        children: [
          for (final item in _DetailTab.values)
            Expanded(
              child: InkWell(
                key: ValueKey('detail-tab-${item.name}'),
                onTap: () => onSelected(item),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      labels[item]!,
                      style: TextStyle(
                        color: selected == item
                            ? palette.foreground
                            : palette.textOn(palette.background, opacity: .45),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 3,
                      width: selected == item ? 34 : 0,
                      color: palette.accent,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    final visibility = headerVisibility;
    if (visibility == null) return tabs;
    return ValueListenableBuilder<double>(
      valueListenable: visibility,
      child: tabs,
      builder: (context, opacity, child) => IgnorePointer(
        ignoring: opacity <= .01,
        child: Opacity(
          key: const ValueKey('detail-reader-tabs-opacity'),
          opacity: opacity,
          child: child,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabHeaderDelegate oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.palette != palette ||
      oldDelegate.headerVisibility != headerVisibility ||
      oldDelegate.extent != extent;
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.palette);

  final String label;
  final String? value;
  final MangaDetailPalette palette;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              color: palette.textOn(palette.background, opacity: .48),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value ?? 'Мэдээлэл оруулаагүй',
            style: TextStyle(
              color: palette.foreground,
              fontSize: 13,
              height: 1.6,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _InformationKeyword extends StatelessWidget {
  const _InformationKeyword({required this.keyword, required this.palette});

  final String keyword;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: palette.foreground.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: palette.foreground.withValues(alpha: .06)),
    ),
    child: Text(
      '#$keyword',
      style: TextStyle(
        color: palette.textOn(palette.background, opacity: .82),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

// Kept for compact status labels used by the detail variants.
// ignore: unused_element
class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color.computeLuminance() > .45 ? Colors.black : Colors.white,
        fontSize: 9,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
}
