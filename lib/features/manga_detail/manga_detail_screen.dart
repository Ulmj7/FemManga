import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/widgets/catalog_auto_refresh.dart';
import '../../core/widgets/catalog_load_state.dart';
import '../../core/comments/comment_models.dart';
import '../../core/comments/comment_sheet.dart';
import '../../core/comments/comments_service.dart';
import '../../core/comments/live_comments.dart';
import '../../core/history/reading_history_sync.dart';
import '../../core/local_state.dart';
import '../../core/widgets.dart';
import '../../core/reader/reader_options_menu.dart';
import '../../core/reader/reader_scroll_controller.dart';
import '../reader/reader_navigation.dart';
import '../../core/theme/manga_detail_theme.dart';
import 'widgets/chapter_collection.dart';
import 'widgets/manga_detail_hero.dart';
import 'tabs/chapters_tab.dart';
import 'tabs/comments_tab.dart';
import 'tabs/detail_tab.dart';
import 'tabs/detail_tab_bar.dart';
import 'tabs/details_tab.dart';
import 'tabs/information_tab.dart';
import '../chat/chat_navigation.dart';
import '../profile/profile_navigation.dart';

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
    tab = widget.openComments ? DetailTab.comments : DetailTab.details;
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
      tab = widget.openComments ? DetailTab.comments : DetailTab.details;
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
          tab != DetailTab.comments ||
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
      if (mounted && tab == DetailTab.comments) commentFocus.requestFocus();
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
      if (mounted && tab == DetailTab.comments) commentFocus.requestFocus();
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
      if (mounted && tab == DetailTab.comments) commentFocus.requestFocus();
    });
  }

  void _closeLiveComposer() {
    commentFocus.unfocus();
    setState(() => liveReplyTo = liveEditing = null);
  }

  bool expanded = false, reversed = true;
  ChapterViewMode viewMode = ChapterViewMode.grid;
  DetailTab tab = DetailTab.details;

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
    final content = _content(context, loader);
    if (loader == null || !ref.watch(catalogAutoRefreshProvider)) {
      return content;
    }
    return CatalogAutoRefresh(
      onRefresh: () async {
        try {
          final detail = remoteMangaDetailProvider(widget.id);
          if (ref.read(detail).isLoading) return;
          ref.invalidate(detail);
          await ref.read(detail.future);
        } catch (_) {
          // The detail provider exposes the error and retry state to the page.
        }
      },
      child: content,
    );
  }

  Widget _content(BuildContext context, CatalogLoader? loader) {
    MangaDetailData? fetched;
    if (loader == null) {
      fetched = ref.watch(catalogProvider).find(widget.id);
    } else {
      final result = ref.watch(remoteMangaDetailProvider(widget.id));
      if (result.isLoading && (!result.hasValue || result.isReloading)) {
        return const CatalogLoadState();
      }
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
            bottomNavigationBar: tab == DetailTab.comments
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
                              delegate: DetailTabBarDelegate(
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
                              DetailTab.details => [
                                SliverToBoxAdapter(
                                  child: DetailsTab(
                                    manga: manga,
                                    palette: palette,
                                    store: store,
                                    remoteCheckpoint: remoteCheckpoint,
                                    scrollController: scrollController,
                                    headerVisibility: _headerVisibility,
                                    onHeaderVisibilityChanged: (value) {
                                      if (mounted && tab == DetailTab.details) {
                                        _headerVisibility.value = value;
                                      }
                                    },
                                  ),
                                ),
                              ],
                              DetailTab.chapters => [
                                SliverToBoxAdapter(
                                  child: ChaptersTab(
                                    manga: manga,
                                    chapters: chapters,
                                    palette: palette,
                                    checkpoint:
                                        store.latest(manga.id) ??
                                        remoteCheckpoint,
                                    reversed: reversed,
                                    mode: viewMode,
                                    onReverse: () =>
                                        setState(() => reversed = !reversed),
                                    onMode: (mode) =>
                                        setState(() => viewMode = mode),
                                    onOpen: (chapter) =>
                                        openReader(context, manga, chapter),
                                  ),
                                ),
                              ],
                              DetailTab.information => [
                                SliverToBoxAdapter(
                                  child: InformationTab(
                                    manga: manga,
                                    palette: palette,
                                  ),
                                ),
                              ],

                              DetailTab.comments => [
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
                                        child: CommentsTab(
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
