import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/home_feed_data.dart';
import '../../core/widgets.dart';
import 'data/mock_ranking.dart';
import 'domain/ranking.dart';
import 'presentation/home_widgets.dart';
import 'presentation/ranking_section.dart';
import 'theater/theater_item.dart';
import 'theater/theater_stage.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.items = homeTheaterItems,
    this.feed = homePreviewFeed,
    this.rankings = MockRanking.entries,
    this.onItemSelected,
    this.onSearchPressed,
    this.onProfilePressed,
    this.onMangaSelected,
    this.onMangaCommentsSelected,
    this.onMangaHeroSelected,
    this.onContinueReading,
    this.onUserSelected,
    this.onMenuPressed,
    this.onSectionPressed,
    this.onRetry,
    this.errorMessage,
    this.onRefresh,
    this.onLatestChapterSelected,
    this.onReaderNoteSelected,
    this.notesErrorMessage,
    this.onNotesRetry,
    this.onMoreNotes,
    this.notesLoadingMore = false,
    this.autoplayEnabled = true,
    this.avatarPath,
    this.profileName = '',
  });
  final Future<void> Function()? onRefresh;
  final ValueChanged<MangaPreview>? onLatestChapterSelected;
  final ValueChanged<ReaderNote>? onReaderNoteSelected;
  final String? notesErrorMessage;
  final VoidCallback? onNotesRetry, onMoreNotes;
  final bool notesLoadingMore;
  final String? errorMessage;
  final List<TheaterItem> items;
  final HomeFeedData feed;
  final Map<RankingPeriod, List<RankingEntry>> rankings;
  final ValueChanged<TheaterItem>? onItemSelected;
  final VoidCallback? onSearchPressed, onProfilePressed, onMenuPressed, onRetry;
  final ValueChanged<String>? onMangaSelected,
      onMangaCommentsSelected,
      onUserSelected;
  final void Function(String id, String heroTag)? onMangaHeroSelected;
  final ValueChanged<ContinueReadingItem>? onContinueReading;
  final ValueChanged<HomeSection>? onSectionPressed;
  final bool autoplayEnabled;
  final String? avatarPath;
  final String profileName;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  final _sectionKeys = {
    for (final section in HomeSection.values) section: GlobalKey(),
  };
  bool _overlayOpen = false, _solidHeader = false, _theaterVisible = true;
  bool _notesVisible = false;
  double _theaterHeight = 360;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final solid = _scroll.offset > 8 || widget.items.isEmpty;
    final visible = _scroll.offset < _theaterHeight - HomeHeader.height;
    final box = _sectionKeys[HomeSection.readerNotes]?.currentContext
        ?.findRenderObject();
    final top = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero).dy
        : null;
    final notesVisible =
        top != null &&
        box is RenderBox &&
        top <
            MediaQuery.sizeOf(context).height -
                94 -
                MediaQuery.paddingOf(context).bottom &&
        top + box.size.height >
            MediaQuery.paddingOf(context).top + HomeHeader.height;
    if (solid != _solidHeader ||
        visible != _theaterVisible ||
        notesVisible != _notesVisible) {
      setState(() {
        _solidHeader = solid;
        _theaterVisible = visible;
        _notesVisible = notesVisible;
      });
    }
  }

  Future<void> _sheet(Widget child) async {
    setState(() => _overlayOpen = true);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: child,
          ),
        ),
      ),
    );
    if (mounted) setState(() => _overlayOpen = false);
  }

  void _availability(String title, String message) => _sheet(
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(message),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Хаах'),
        ),
      ],
    ),
  );

  void _manga(String id) => widget.onMangaSelected != null
      ? widget.onMangaSelected!(id)
      : _availability('Унших', 'Унших контент хараахан нэмэгдээгүй байна.');
  void _user(String id) => widget.onUserSelected != null
      ? widget.onUserSelected!(id)
      : _availability(
          'Уншигч',
          'Хэрэглэгчийн мэдээлэл хараахан холбогдоогүй байна.',
        );

  void _note(ReaderNote note) {
    if (widget.onReaderNoteSelected case final selected?) {
      selected(note);
      return;
    }
    final callback = widget.onMangaCommentsSelected;
    if (callback != null) {
      callback(note.mangaId);
    } else {
      _manga(note.mangaId);
    }
  }

  void _openSection(
    HomeSection section,
    String title,
    List<MangaPreview> items,
  ) {
    if (widget.onSectionPressed != null) {
      widget.onSectionPressed!(section);
    } else if (items.isNotEmpty) {
      _sheet(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            for (final item in items)
              ListTile(
                title: Text(item.title),
                onTap: () {
                  Navigator.pop(context);
                  _manga(item.id);
                },
              ),
          ],
        ),
      );
    } else {
      _availability(title, 'Контент хараахан нэмэгдээгүй байна.');
    }
  }

  Widget _refreshable(Widget child) => widget.onRefresh == null
      ? child
      : RefreshIndicator(onRefresh: widget.onRefresh!, child: child);

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
    final size = MediaQuery.sizeOf(context);
    _theaterHeight = size.width >= 1024
        ? 600
        : size.width >= 768
        ? 520
        : (size.height * .42).clamp(360.0, 460.0);
    final feed = widget.feed;
    final placeholders =
        feed.previewPlaceholders || feed.state == FeedState.loading;
    final notesPlaceholders =
        placeholders ||
        (feed.notesState == FeedState.loading && feed.readerNotes.isEmpty);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            _refreshable(
              CustomScrollView(
                key: const PageStorageKey('home-scroll'),
                controller: _scroll,
                physics: widget.onRefresh == null
                    ? null
                    : const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: widget.items.isEmpty
                        ? const SizedBox(height: HomeHeader.height)
                        : TheaterStage(
                            items: widget.items,
                            stageTopInset: HomeHeader.height,
                            autoplayEnabled:
                                widget.autoplayEnabled &&
                                !_overlayOpen &&
                                _theaterVisible &&
                                TickerMode.valuesOf(context).enabled &&
                                (ModalRoute.of(context)?.isCurrent ?? true),
                            onItemSelected:
                                widget.onItemSelected ??
                                (item) => _manga(item.id),
                          ),
                  ),
                  SliverToBoxAdapter(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: AppColors.background,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1280),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (feed.state == FeedState.error)
                                Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: AppColors.surface.withValues(
                                        alpha: .82,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: AppColors.homeCardBorder,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.cloud_off_rounded,
                                            color: AppColors.muted,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              widget.errorMessage ??
                                                  'Контент ачаалж чадсангүй.',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          if (widget.onRetry != null)
                                            TextButton(
                                              onPressed: widget.onRetry,
                                              child: const Text(
                                                'Дахин оролдох',
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (notesPlaceholders ||
                                  feed.readerNotes.isNotEmpty)
                                ReaderNotesSection(
                                  autoplayEnabled:
                                      widget.autoplayEnabled &&
                                      _notesVisible &&
                                      !_overlayOpen,
                                  key: _sectionKeys[HomeSection.readerNotes],
                                  notes: feed.readerNotes,
                                  placeholder: notesPlaceholders,
                                  onNote: _note,
                                  onUser: _user,
                                ),
                              if (widget.notesErrorMessage case final message?)
                                EmptyState(
                                  'Сэтгэгдэл ачаалж чадсангүй',
                                  message,
                                  icon: Icons.chat_bubble_outline_rounded,
                                  action: widget.onNotesRetry == null
                                      ? null
                                      : OutlinedButton(
                                          key: const ValueKey(
                                            'home-comments-retry',
                                          ),
                                          onPressed: widget.onNotesRetry,
                                          child: const Text('Дахин оролдох'),
                                        ),
                                )
                              else if (widget.onMoreNotes != null)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 8,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: OutlinedButton(
                                      key: const ValueKey('home-comments-more'),
                                      onPressed: widget.notesLoadingMore
                                          ? null
                                          : widget.onMoreNotes,
                                      child: Text(
                                        widget.notesLoadingMore
                                            ? 'Ачаалж байна…'
                                            : 'Цааш үзэх',
                                      ),
                                    ),
                                  ),
                                ),
                              if (placeholders ||
                                  feed.latestChapters.isNotEmpty)
                                HomePosterSection(
                                  key: _sectionKeys[HomeSection.latestChapters],
                                  title: 'Сүүлд орсон бүлэг',
                                  items: feed.latestChapters,
                                  chapter: feed.latestChapters.any(
                                    (item) => item.chapterId != null,
                                  ),
                                  onPreviewSelected:
                                      widget.onLatestChapterSelected,
                                  posterHeight: 199,
                                  placeholder: placeholders,
                                  onSelected: _manga,
                                  onMore: () => _openSection(
                                    HomeSection.latestChapters,
                                    'Сүүлд орсон бүлэг',
                                    feed.latestChapters,
                                  ),
                                ),
                              RankingSection(
                                entries: widget.rankings,
                                onSelected: _manga,
                              ),
                              if (placeholders || feed.completed.isNotEmpty)
                                HomePosterSection(
                                  key: _sectionKeys[HomeSection.completed],
                                  title: 'Дууссан',
                                  items: feed.completed,
                                  placeholder: placeholders,
                                  onSelected: _manga,
                                  onMore: () => _openSection(
                                    HomeSection.completed,
                                    'Дууссан',
                                    feed.completed,
                                  ),
                                ),
                              SizedBox(
                                height:
                                    94 + MediaQuery.paddingOf(context).bottom,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: HomeHeader(
                avatarPath: widget.avatarPath,
                profileName: widget.profileName,
                solid: _solidHeader || widget.items.isEmpty,
                onSearch:
                    widget.onSearchPressed ??
                    () => _availability(
                      'Хайх',
                      'Хайх контент хараахан нэмэгдээгүй байна.',
                    ),
                onProfile:
                    widget.onProfilePressed ??
                    () => _availability(
                      'Миний бүртгэл',
                      'Бүртгэлийн үйлчилгээ хараахан холбогдоогүй байна.',
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
