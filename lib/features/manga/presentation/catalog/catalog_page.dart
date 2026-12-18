import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/catalog_auto_refresh.dart';
import '../../application/manga_catalog_controller.dart';
import '../../domain/manga.dart';
import '../../domain/catalog_options.dart';
import '../../domain/manga_repository.dart';
import '../../manga_routes.dart';
import '../manga_labels.dart';
import 'widgets/catalog_results.dart';

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.repository,
    this.autoRefresh = false,
    this.onMangaSelected,
  });

  final MangaRepository repository;
  final bool autoRefresh;
  final ValueChanged<String>? onMangaSelected;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  final _resultsScroll = ScrollController();
  late MangaCatalogController _catalogController;
  CatalogView _view = CatalogView.grid;

  // Keep the user's text independently of the effective, two-character query.
  // A one-character draft still browses the selected genre's full catalog.
  int get _minimumQueryLength => _catalogController.isRemote ? 1 : 2;
  int get _queryLength => _searchController.text.trim().characters.length;
  MangaGenre? get _selectedGenre =>
      _catalogController.filter.genres.firstOrNull;

  @override
  void initState() {
    super.initState();
    _catalogController = MangaCatalogController(widget.repository)..load();
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  @override
  void didUpdateWidget(covariant CatalogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _catalogController.dispose();
      _catalogController = MangaCatalogController(widget.repository)..load();
      _searchController.clear();
      _resetScroll();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    _resultsScroll.dispose();
    _catalogController.dispose();
    super.dispose();
  }

  void _dismissKeyboard() => _searchFocus.unfocus();

  void _onSearchFocusChanged() => setState(() {});

  void _goBack() {
    _dismissKeyboard();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(MangaRoutes.home);
    }
  }

  // Only user changes reset the list. Repository notifications and a detail
  // route returning to this page leave the current scroll position untouched.
  void _resetScroll() {
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
  }

  void _setQuery(String value) {
    _resetScroll();
    final query = value.trim();
    _catalogController.setQuery(
      query.characters.length >= _minimumQueryLength ? query : '',
    );
  }

  void _clearSearch() {
    _searchController.clear();
    _setQuery('');
  }

  void _setGenre(MangaGenre? genre) {
    _dismissKeyboard();
    if (_selectedGenre == genre) return;
    _resetScroll();
    _catalogController.setGenre(genre);
  }

  void _setView(CatalogView view) {
    if (_view == view) return;
    _resetScroll();
    setState(() => _view = view);
  }

  void _selectManga(String id) {
    _dismissKeyboard();
    widget.onMangaSelected?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final screen = AnnotatedRegion(
      value: AppTheme.systemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: AnimatedBuilder(
                animation: _catalogController,
                builder: (context, _) => LayoutBuilder(
                  builder: (context, constraints) => Column(
                    children: [
                      _buildHeader(),
                      Expanded(child: _buildResults(constraints.maxWidth)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.autoRefresh && _catalogController.isRemote
        ? CatalogAutoRefresh(
            onRefresh: () => _catalogController.refresh(),
            child: screen,
          )
        : screen;
  }

  Widget _buildHeader() {
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AnimatedContainer(
              key: const ValueKey('catalog-search-bar'),
              duration: Duration(
                milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 140,
              ),
              curve: Curves.easeOut,
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.socialButton,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: _searchFocus.hasFocus
                      ? AppColors.gold.withValues(alpha: .42)
                      : AppColors.text.withValues(alpha: .08),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('catalog-search-back'),
                    onPressed: _goBack,
                    tooltip: 'Буцах',
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    padding: EdgeInsets.zero,
                    color: AppColors.text.withValues(alpha: .8),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                  Expanded(child: _buildSearchField()),
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      key: const ValueKey('catalog-search-clear'),
                      onPressed: _clearSearch,
                      tooltip: 'Хайлтыг цэвэрлэх',
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      padding: EdgeInsets.zero,
                      color: AppColors.text.withValues(alpha: .6),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildGenres(),
          if (_catalogController.isRemote) _buildStatuses(),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: TextField(
        key: const ValueKey('catalog-search-field'),
        controller: _searchController,
        focusNode: _searchFocus,
        autofocus: false,
        textInputAction: TextInputAction.search,
        onChanged: _setQuery,
        onSubmitted: (_) => _dismissKeyboard(),
        style: const TextStyle(color: AppColors.heading, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Манга хайх…',
          hintStyle: TextStyle(
            color: AppColors.text.withValues(alpha: .5),
            fontSize: 14,
          ),
          filled: false,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 14,
            horizontal: 8,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildGenres() {
    return SingleChildScrollView(
      key: const ValueKey('catalog-genre-selector'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (_catalogController.isRemote) ...[
            _apiGenreChip(null),
            for (final genre in _catalogController.genreOptions) ...[
              const SizedBox(width: 8),
              _apiGenreChip(genre),
            ],
          ] else ...[
            _genreChip(null),
            for (final genre in MangaGenre.values) ...[
              const SizedBox(width: 8),
              _genreChip(genre),
            ],
          ],
        ],
      ),
    );
  }

  Widget _apiGenreChip(CatalogGenre? genre) => ChoiceChip(
    key: ValueKey('catalog-api-genre-${genre?.slug ?? 'all'}'),
    label: Text(genre == null ? 'Бүгд' : '${genre.name} · ${genre.count}'),
    selected: _catalogController.remoteGenre == genre?.slug,
    onSelected: (_) {
      _dismissKeyboard();
      _resetScroll();
      _catalogController.setRemoteGenre(genre?.slug);
    },
  );

  Widget _buildStatuses() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        Expanded(
          child: DropdownButton<String>(
            key: const ValueKey('catalog-status-filter'),
            isExpanded: true,
            value: _catalogController.remoteStatus ?? '',
            items: [
              const DropdownMenuItem(value: '', child: Text('Бүх төлөв')),
              for (final status in _catalogController.statuses)
                DropdownMenuItem(
                  value: status.id,
                  child: Text(
                    status.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) {
              _dismissKeyboard();
              _resetScroll();
              _catalogController.setRemoteStatus(id == '' ? null : id);
            },
          ),
        ),
        PopupMenuButton<GenreSort>(
          key: const ValueKey('catalog-genre-sort'),
          tooltip: 'Төрөл эрэмбэлэх',
          icon: const Icon(Icons.sort_by_alpha_rounded),
          initialValue: _catalogController.genreSort,
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: GenreSort.count,
              child: Text('Төрөл: тоогоор'),
            ),
            PopupMenuItem(value: GenreSort.name, child: Text('Төрөл: нэрээр')),
          ],
          onSelected: _catalogController.setGenreSort,
        ),
        if (_catalogController.genreBrowsing)
          PopupMenuButton<GenreSeriesSort>(
            key: const ValueKey('catalog-series-sort'),
            tooltip: 'Манга эрэмбэлэх',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _catalogController.seriesSort,
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: GenreSeriesSort.popular,
                child: Text('Алдартай'),
              ),
              PopupMenuItem(
                value: GenreSeriesSort.latest,
                child: Text('Сүүлд нэмэгдсэн'),
              ),
            ],
            onSelected: (sort) {
              _resetScroll();
              _catalogController.setSeriesSort(sort);
            },
          ),
      ],
    ),
  );

  Widget _genreChip(MangaGenre? genre) {
    final selected = _selectedGenre == genre;
    final radius = BorderRadius.circular(18);
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 140,
    );
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        key: ValueKey('catalog-genre-surface-${genre?.name ?? 'all'}'),
        duration: duration,
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 34),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.gold.withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: radius,
        ),
        // Paint the border above the ink without adding an inset to its target.
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: .24)
                : Colors.transparent,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('catalog-genre-${genre?.name ?? 'all'}'),
            onTap: () => _setGenre(genre),
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: AnimatedDefaultTextStyle(
                duration: duration,
                curve: Curves.easeOut,
                style: TextStyle(
                  color: selected
                      ? AppColors.goldLight
                      : AppColors.text.withValues(alpha: .6),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
                child: Text(genre?.label ?? 'Бүгд'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResults(double width) {
    final manga = _catalogController.visibleManga;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final columns = catalogGridColumns(width, scale);
    final tileWidth = (width - 32 - (columns - 1) * 14) / columns;
    final results = CustomScrollView(
      key: const ValueKey('catalog-results-scroll'),
      controller: _resultsScroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_catalogController.isRemote && _queryLength == 1) ...[
                  Text(
                    'Нэрээр хайхын тулд 2 тэмдэгт бичнэ үү',
                    style: TextStyle(
                      color: AppColors.text.withValues(alpha: .65),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  key: const ValueKey('catalog-results-heading'),
                  children: [
                    Expanded(
                      child: Wrap(
                        key: const ValueKey('catalog-results-summary'),
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _queryLength >= _minimumQueryLength
                                ? 'Хайлтын илэрц'
                                : 'Манга сонирхох',
                            style: const TextStyle(
                              color: AppColors.heading,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            _catalogController.isLoading
                                ? 'Ачаалж байна…'
                                : _catalogController.error != null
                                ? 'Дахин ачаална уу'
                                : '${manga.length} манга',
                            style: TextStyle(
                              color: AppColors.text.withValues(alpha: .5),
                              fontSize: 11,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildViewToggle(),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_catalogController.isLoading)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverToBoxAdapter(
              child: CatalogResultsSkeleton(view: _view),
            ),
          )
        else if (_catalogController.error != null)
          _message(
            icon: Icons.cloud_off_rounded,
            title: 'Ачаалж чадсангүй',
            text: _catalogController.error!,
            action: OutlinedButton.icon(
              onPressed: _catalogController.load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Дахин оролдох'),
            ),
          )
        else if (_catalogController.totalCount == 0 &&
            !_catalogController.hasRemoteFilters)
          _message(
            icon: Icons.auto_stories_outlined,
            title: 'Каталог хоосон байна',
            text: 'Одоогоор харуулах манга алга. Дараа дахин зочлоорой.',
          )
        else if (manga.isEmpty)
          _message(
            icon: Icons.search_off_rounded,
            title: 'Илэрц олдсонгүй',
            text: _emptyResultDescription(),
            action: _selectedGenre == null
                ? null
                : OutlinedButton(
                    onPressed: () => _setGenre(null),
                    child: const Text('Бүх төрлийг харах'),
                  ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: _view == CatalogView.grid
                ? SliverGrid.builder(
                    itemCount: manga.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 20,
                      mainAxisExtent: catalogGridMainAxisExtent(
                        tileWidth,
                        scale,
                      ),
                    ),
                    itemBuilder: (context, index) => CatalogResultGridTile(
                      manga: manga[index],
                      onTap: widget.onMangaSelected == null
                          ? null
                          : () => _selectManga(manga[index].id),
                    ),
                  )
                : SliverList.separated(
                    itemCount: manga.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => CatalogResultListTile(
                      manga: manga[index],
                      onTap: widget.onMangaSelected == null
                          ? null
                          : () => _selectManga(manga[index].id),
                    ),
                  ),
          ),
        if (_catalogController.hasMore ||
            _catalogController.loadingMore ||
            _catalogController.moreError != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                children: [
                  Text(
                    '${_catalogController.totalCount} / ${_catalogController.serverTotal} манга',
                  ),
                  if (_catalogController.moreError != null)
                    Text(
                      _catalogController.moreError!,
                      textAlign: TextAlign.center,
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const ValueKey('catalog-load-more'),
                    onPressed: _catalogController.loadingMore
                        ? null
                        : _catalogController.loadMore,
                    child: Text(
                      _catalogController.loadingMore
                          ? 'Ачаалж байна…'
                          : 'Цааш үзэх',
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return _catalogController.isRemote
        ? RefreshIndicator(
            onRefresh: _catalogController.refresh,
            child: results,
          )
        : results;
  }

  String _emptyResultDescription() {
    if (_catalogController.isRemote) {
      return 'Сонгосон хайлт, төрөл, төлөвт тохирох манга алга.';
    }
    final genre = _selectedGenre;
    final query = _catalogController.filter.query;
    if (genre != null) {
      return query.isEmpty
          ? '${genre.label} төрөлд манга одоогоор алга.'
          : '“$query” хайлт болон ${genre.label} төрөлд тохирох манга алга.';
    }
    return '“$query” нэртэй манга олдсонгүй. Өөр нэрээр хайгаад үзээрэй.';
  }

  Widget _buildViewToggle() {
    final nextView = _view == CatalogView.grid
        ? CatalogView.list
        : CatalogView.grid;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.text.withValues(alpha: .035),
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.text.withValues(alpha: .07)),
      ),
      child: IconButton(
        key: const ValueKey('catalog-view-toggle'),
        onPressed: () => _setView(nextView),
        tooltip: nextView == CatalogView.grid
            ? 'Торлон харах'
            : 'Жагсаалтаар харах',
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        style: IconButton.styleFrom(
          foregroundColor: AppColors.text.withValues(alpha: .7),
          shape: const CircleBorder(),
        ),
        icon: Icon(
          nextView == CatalogView.grid
              ? Icons.grid_view_rounded
              : Icons.view_agenda_outlined,
          size: 18,
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String text,
    Widget? action,
  }) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 16, 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.fieldBorder),
                  ),
                  child: Icon(icon, color: AppColors.gold, size: 32),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.heading,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.text.withValues(alpha: .65),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 20), action],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
