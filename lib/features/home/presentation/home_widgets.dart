import 'dart:math' as math;
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/app_theme.dart';
import '../../../core/home_feed_data.dart';
import '../../../core/media/cover_image_provider.dart';
import '../../../core/widgets/comment_skin_background.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/router/active_tab.dart';
import '../home_routes.dart';
import 'edge_compressing_carousel.dart';
import 'home_design.dart';

part 'reader_note_layout.dart';

class HomeHeader extends StatelessWidget {
  static const double height = 80;

  const HomeHeader({
    super.key,
    required this.solid,
    required this.onSearch,
    required this.onProfile,
    this.avatarPath,
    this.profileName = '',
  });
  final bool solid;
  final VoidCallback onSearch, onProfile;
  final String? avatarPath;
  final String profileName;
  @override
  Widget build(BuildContext context) {
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
    );
    final sectionInset = homeSectionInset(context);
    final headerInset = sectionInset > 24 ? 24.0 : sectionInset;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: solid ? 14 : 0,
          sigmaY: solid ? 14 : 0,
        ),
        child: AnimatedContainer(
          key: const ValueKey('home-header'),
          duration: duration,
          height: HomeHeader.height,
          padding: EdgeInsets.symmetric(horizontal: headerInset),
          decoration: BoxDecoration(
            color: solid ? AppColors.homeHeaderSurface : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: solid ? AppColors.homeCardBorder : Colors.transparent,
              ),
            ),
            boxShadow: solid
                ? const [
                    BoxShadow(
                      color: Color(0x3D000000),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ]
                : const [],
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Doll’s Manga',
                  header: true,
                  child: const ExcludeSemantics(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Doll’s',
                            style: TextStyle(
                              fontSize: 23,
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -1,
                              color: AppColors.text,
                            ),
                          ),
                          TextSpan(
                            text: ' MANGA',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 3,
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _HomeHeaderAction(
                tooltip: 'Хайх',
                onPressed: onSearch,
                iconPath: 'assets/icons/figma/search.svg',
              ),
              const SizedBox(width: 4),
              _HomeHeaderAction(
                tooltip: 'Миний бүртгэл',
                onPressed: onProfile,
                iconPath: 'assets/icons/figma/profile.svg',
                child: UserAvatar(
                  avatarPath ?? '',
                  size: 32,
                  fallbackLabel: profileName.isEmpty ? '?' : profileName,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeaderAction extends StatelessWidget {
  const _HomeHeaderAction({
    required this.tooltip,
    required this.onPressed,
    required this.iconPath,
    this.child,
  });

  final String tooltip, iconPath;
  final VoidCallback onPressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: .04),
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.homeCardBorder),
      ),
      child: InkResponse(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: child ?? SvgPicture.asset(iconPath, width: 22, height: 22),
          ),
        ),
      ),
    ),
  );
}

class SkeletonBar extends StatelessWidget {
  const SkeletonBar({super.key, this.width = 64, this.height = 10});
  final double width, height;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.raised,
      borderRadius: BorderRadius.circular(5),
    ),
  );
}

class MangaPreviewCard extends StatelessWidget {
  const MangaPreviewCard({
    super.key,
    required this.width,
    this.item,
    this.onTap,
    this.chapter = false,
    this.heroTag,
  });
  final double width;
  final MangaPreview? item;
  final VoidCallback? onTap;
  final bool chapter;
  final String? heroTag;
  @override
  Widget build(BuildContext context) {
    final poster = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.raised, AppColors.surface],
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: Semantics(
        label: item?.title ?? 'Контент хүлээгдэж байна',
        button: item != null,
        child: InkWell(
          onTap: item == null ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HeroMode(
                enabled:
                    heroTag != null && !MediaQuery.disableAnimationsOf(context),
                child: Hero(
                  tag: heroTag ?? 'disabled-poster',
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          poster,
                          if (item?.posterAssetPath case final String path)
                            Image(
                              image: coverImageProvider(path),
                              fit: BoxFit.cover,
                              excludeFromSemantics: true,
                              errorBuilder: (_, error, stack) => poster,
                            ),
                          if (item?.status case final MangaStatus status)
                            Positioned(
                              top: 8,
                              left: 8,
                              right: 4,
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        item?.statusColor ??
                                        (status == MangaStatus.completed
                                            ? const Color(0xCC087B61)
                                            : status == MangaStatus.hiatus
                                            ? const Color(0xCC087F8C)
                                            : const Color(0x99545D62)),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Text(
                                    item?.statusName ??
                                        switch (status) {
                                          MangaStatus.completed => 'ДУУССАН',
                                          MangaStatus.ongoing =>
                                            'ҮРГЭЛЖИЛЖ БУЙ',
                                          MangaStatus.incomplete => 'ДУУСААГҮЙ',
                                          MangaStatus.hiatus =>
                                            'ГАРАЛТ ТҮР ЗОГССОН',
                                        },
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.text,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (item case final MangaPreview manga) ...[
                Text(
                  manga.title,
                  maxLines: chapter ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (chapter && manga.chapterLabel != null)
                  Text(
                    manga.chapterLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (chapter && manga.publishedTimeLabel != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 11,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          manga.publishedTimeLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
              ] else ...[
                SkeletonBar(width: width * .85),
                const SizedBox(height: 6),
                SkeletonBar(width: width * .55),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class HomeSectionView extends StatelessWidget {
  const HomeSectionView({
    super.key,
    required this.title,
    required this.items,
    required this.onSelected,
    this.onMore,
    this.placeholder = false,
    this.chapter = false,
    this.onHeroSelected,
    this.onPreviewSelected,
  });
  final String title;
  final List<MangaPreview> items;
  final ValueChanged<String> onSelected;
  final void Function(String id, String heroTag)? onHeroSelected;
  final ValueChanged<MangaPreview>? onPreviewSelected;
  final VoidCallback? onMore;
  final bool placeholder, chapter;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final cardWidth = width >= 768
          ? 160.0
          : ((width - 56) / 3).clamp(100.0, 116.0);
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HomeSectionHeader(title: title, onMore: onMore),
            const SizedBox(height: 14),
            SizedBox(
              height:
                  cardWidth * 1.5 +
                  math.max(chapter ? 66 : 48, (chapter ? 66 : 48) * textScale),
              child: ListView.separated(
                key: PageStorageKey('row-$title'),
                scrollDirection: Axis.horizontal,
                physics: HomeCarouselPhysics(
                  extent: cardWidth + 16,
                  parent: const ClampingScrollPhysics(),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: homeSectionInset(context),
                ),
                itemCount: placeholder ? 5 : math.min(10, items.length),
                separatorBuilder: (_, i) => const SizedBox(width: 16),
                itemBuilder: (_, i) => MangaPreviewCard(
                  width: cardWidth,
                  item: placeholder ? null : items[i],
                  chapter: chapter,
                  heroTag: placeholder || onHeroSelected == null
                      ? null
                      : 'home-$title-${items[i].id}',
                  onTap: placeholder
                      ? null
                      : () => onPreviewSelected != null
                            ? onPreviewSelected!(items[i])
                            : onHeroSelected != null
                            ? onHeroSelected!(
                                items[i].id,
                                'home-$title-${items[i].id}',
                              )
                            : onSelected(items[i].id),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class ContinueReadingSection extends StatelessWidget {
  const ContinueReadingSection({
    super.key,
    required this.items,
    required this.onSelected,
    this.placeholder = false,
  });

  final List<ContinueReadingItem> items;
  final ValueChanged<ContinueReadingItem> onSelected;
  final bool placeholder;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HomeSectionHeader(title: 'Үргэлжлүүлэх'),
        const SizedBox(height: 14),
        EdgeCompressingCarousel(
          storageKey: const PageStorageKey('home-continue-reading'),
          itemWidth: 135,
          itemSpacing: 16,
          horizontalPadding: homeSectionInset(context),
          borderRadius: BorderRadius.circular(15),
          maxCoverScale: 1.025,
          height: math
              .max(
                200.0,
                160 + MediaQuery.textScalerOf(context).scale(13) * 2.4,
              )
              .toDouble(),
          itemCount: placeholder ? 5 : math.min(10, items.length),
          itemBuilder: (context, index) {
            final item = placeholder ? null : items[index];
            return _ContinueReadingPoster(
              key: ValueKey(
                'continue-reading-${item?.mangaId ?? 'placeholder-$index'}',
              ),
              item: item,
              onTap: item == null ? null : () => onSelected(item),
            );
          },
        ),
      ],
    ),
  );
}

class _ContinueReadingPoster extends StatelessWidget {
  const _ContinueReadingPoster({super.key, this.item, this.onTap});

  final ContinueReadingItem? item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final path = item?.posterAssetPath;
    return SizedBox(
      width: 135,
      child: Semantics(
        button: item != null,
        label: item == null
            ? 'Үргэлжлүүлэх manga ачаалж байна'
            : '${item!.title}, үргэлжлүүлэх',
        child: DecoratedBox(
          decoration: homeCardDecoration(radius: 15),
          child: Padding(
            padding: const EdgeInsets.all(1),
            child: Material(
              color: AppColors.raised,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: item == null
                    ? const Center(child: SkeletonBar(width: 88))
                    : path == null
                    ? const HomeMissingCover()
                    : EdgeCarouselZoomedCover(
                        child: Image(
                          image: coverImageProvider(path),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high,
                          errorBuilder: (_, _, _) => const HomeMissingCover(),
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

class HomePosterSection extends StatelessWidget {
  const HomePosterSection({
    super.key,
    required this.title,
    required this.items,
    required this.onSelected,
    this.onMore,
    this.placeholder = false,
    this.posterHeight = 200,
    this.chapter = false,
    this.onPreviewSelected,
  });

  final String title;
  final List<MangaPreview> items;
  final ValueChanged<String> onSelected;
  final VoidCallback? onMore;
  final bool placeholder;
  final double posterHeight;
  final bool chapter;
  final ValueChanged<MangaPreview>? onPreviewSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeSectionHeader(title: title, onMore: onMore),
        const SizedBox(height: 14),
        EdgeCompressingCarousel(
          storageKey: PageStorageKey('poster-row-$title'),
          height: posterHeight,
          itemWidth: 135,
          itemSpacing: 16,
          horizontalPadding: homeSectionInset(context),
          borderRadius: BorderRadius.circular(15),
          maxCoverScale: 1.025,
          itemCount: placeholder ? 5 : math.min(10, items.length),
          itemBuilder: (context, index) {
            final item = placeholder ? null : items[index];
            return Semantics(
              key: ValueKey(
                'home-poster-$title-${item?.chapterId ?? item?.id ?? index}',
              ),
              button: item != null,
              label: item?.title,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.raised,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: AppColors.homeCardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: Material(
                    color: AppColors.raised,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: item == null
                          ? null
                          : () => onPreviewSelected != null
                                ? onPreviewSelected!(item)
                                : onSelected(item.id),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item?.posterAssetPath case final String path)
                            EdgeCarouselZoomedCover(
                              child: Image(
                                image: coverImageProvider(path),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const HomeMissingCover(),
                              ),
                            )
                          else if (item != null)
                            const HomeMissingCover(),
                          if (item == null)
                            const Center(child: SkeletonBar(width: 88)),
                          if (chapter && item?.chapterLabel != null)
                            Positioned(
                              left: 8,
                              right: 8,
                              bottom: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black87,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    item!.chapterLabel!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          if (item?.statusName != null || item?.status != null)
                            Positioned(
                              top: 10,
                              left: 9,
                              child: _FigmaStatusPill(
                                status: item?.status,
                                label: item?.statusName,
                                color: item?.statusColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

class _FigmaStatusPill extends StatelessWidget {
  const _FigmaStatusPill({this.status, this.label, this.color});

  final MangaStatus? status;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final (defaultLabel, defaultColor) = switch (status) {
      MangaStatus.completed => ('дууссан', const Color(0xD9058E63)),
      MangaStatus.ongoing => ('үргэлжилж буй', const Color(0xD951575B)),
      MangaStatus.incomplete => ('гаргалт тулсан', const Color(0xD9067590)),
      MangaStatus.hiatus => ('түр зогссон', const Color(0xD951575B)),
      null => ('', const Color(0xD951575B)),
    };
    final label = this.label ?? defaultLabel;
    final color = this.color ?? defaultColor;
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          height: 1.2,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

abstract final class _ReaderNoteColors {
  static const secondary = Color(0xA6F8FAFC);
  static const background = Color(0xFF060B1D);
}

const _readerNoteNameStyle = TextStyle(
  fontSize: 13,
  height: 1.2,
  fontWeight: FontWeight.w600,
);
const _readerNoteTimeStyle = TextStyle(fontSize: 11, height: 1.3);
const _readerNoteCommentStyle = TextStyle(
  fontSize: 14,
  height: 1.4,
  fontWeight: FontWeight.w500,
  letterSpacing: -.15,
);

class ReaderNotesSection extends StatefulWidget {
  const ReaderNotesSection({
    super.key,
    required this.notes,
    required this.onNote,
    required this.onUser,
    this.placeholder = false,
    this.autoplayEnabled = true,
  });
  final List<ReaderNote> notes;
  final ValueChanged<ReaderNote> onNote;
  final ValueChanged<String> onUser;
  final bool placeholder;
  final bool autoplayEnabled;
  @override
  State<ReaderNotesSection> createState() => _ReaderNotesSectionState();
}

class _ReaderNotesSectionState extends State<ReaderNotesSection>
    with WidgetsBindingObserver {
  final _controller = ScrollController();
  Timer? _timer;
  double _extent = 0;
  bool _foreground = true, _interacting = false, _autoMoving = false;
  int _generation = 0;
  int _prefix = 0;

  bool get _canAutoplay =>
      mounted &&
      widget.autoplayEnabled &&
      !widget.placeholder &&
      widget.notes.length > 1 &&
      _foreground &&
      !_interacting &&
      !_autoMoving &&
      _controller.hasClients &&
      _controller.position.hasContentDimensions &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled &&
      (activeTabLocation.value == null ||
          activeTabLocation.value == HomeRoutes.home) &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    activeTabLocation.addListener(_schedule);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedule());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedule());
  }

  @override
  void didUpdateWidget(ReaderNotesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeholder != widget.placeholder ||
        oldWidget.notes.map((n) => n.id).join('|') !=
            widget.notes.map((n) => n.id).join('|')) {
      final oldIndex =
          _extent > 0 && _controller.hasClients && oldWidget.notes.isNotEmpty
          ? ((_controller.offset / _extent).round() - _prefix) %
                oldWidget.notes.length
          : 0;
      final id = oldWidget.notes.isEmpty ? null : oldWidget.notes[oldIndex].id;
      final retained = widget.notes.indexWhere((n) => n.id == id);
      _generation++;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !_controller.hasClients ||
            !_controller.position.hasContentDimensions) {
          return;
        }
        _controller.jumpTo(
          ((math.max(0, retained) + _prefix) * _extent)
              .clamp(0.0, _controller.position.maxScrollExtent)
              .toDouble(),
        );
        _schedule();
      });
    }
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _schedule();
  }

  void _schedule({Duration delay = const Duration(seconds: 5)}) {
    _timer?.cancel();
    if (mounted &&
        _autoMoving &&
        _controller.hasClients &&
        (!_foreground ||
            !widget.autoplayEnabled ||
            MediaQuery.disableAnimationsOf(context) ||
            !TickerMode.valuesOf(context).enabled ||
            (activeTabLocation.value != null &&
                activeTabLocation.value != HomeRoutes.home) ||
            !(ModalRoute.of(context)?.isCurrent ?? true))) {
      _generation++;
      _controller.jumpTo(_controller.offset);
    }
    if (_canAutoplay) _timer = Timer.periodic(delay, (_) => _advance());
  }

  Future<void> _advance() async {
    if (!_canAutoplay || _extent <= 0) return;
    final generation = _generation;
    _normalize();
    final next = (_controller.offset / _extent).round() + 1;
    _autoMoving = true;
    await _controller.animateTo(
      (next * _extent)
          .clamp(0.0, _controller.position.maxScrollExtent)
          .toDouble(),
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
    );
    if (!mounted) return;
    _autoMoving = false;
    if (generation == _generation) _normalize();
    if (_timer?.isActive != true) _schedule();
  }

  void _normalize() {
    if (!_controller.hasClients || widget.notes.isEmpty || _extent <= 0) return;
    final cycle = widget.notes.length * _extent;
    final start = _prefix * _extent;
    if (_prefix > 0 &&
        (_controller.offset >= start + cycle || _controller.offset < start)) {
      _controller.jumpTo(start + (_controller.offset - start) % cycle);
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || _autoMoving) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _interacting = true;
      _timer?.cancel();
    } else if (notification is ScrollEndNotification) {
      _interacting = false;
      _normalize();
      _schedule();
    }
    return false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    activeTabLocation.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = widget.notes, placeholder = widget.placeholder;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = viewportWidth >= 768
        ? 380.0
        : (viewportWidth - 48).clamp(320.0, 360.0).toDouble();
    final scaler = MediaQuery.textScalerOf(context);
    final oldExtent = _extent;
    final oldPrefix = _prefix;
    final loop =
        !placeholder &&
        notes.length > 1 &&
        !MediaQuery.disableAnimationsOf(context);
    _prefix = loop ? 1 : 0;
    _extent = cardWidth + 16;
    if (oldExtent == 0 || oldExtent != _extent || oldPrefix != _prefix) {
      final index = oldExtent > 0 && _controller.hasClients && notes.isNotEmpty
          ? ((_controller.offset / oldExtent).round() - oldPrefix) %
                notes.length
          : 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _controller.hasClients &&
            _controller.position.hasContentDimensions) {
          _controller.jumpTo(
            ((index + _prefix) * _extent)
                .clamp(0.0, _controller.position.maxScrollExtent)
                .toDouble(),
          );
        }
      });
    }
    final commentLines = scaler.scale(14) > 14 * 1.35 ? 2 : 4;
    final headerHeight = math.max(
      44.0,
      scaler.scale(13) * 1.2 + scaler.scale(11) * 1.3 + 2,
    );
    final cardHeight = math
        .max(
          202.0,
          34 +
              math.max(
                168.0,
                headerHeight + 12 + scaler.scale(14) * 1.4 * commentLines,
              ),
        )
        .toDouble();
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HomeSectionHeader(
            title: 'Хэрэглэгчдийн сэтгэгдэл',
            showAccent: false,
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: cardHeight,
            child: Listener(
              onPointerDown: (_) {
                _interacting = true;
                _timer?.cancel();
              },
              onPointerUp: (_) {
                _interacting = false;
                _schedule();
              },
              onPointerCancel: (_) {
                _interacting = false;
                _schedule();
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: ListView.separated(
                  key: const PageStorageKey('home-reader-notes'),
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  physics: HomeCarouselPhysics(
                    extent: cardWidth + 16,
                    parent: const ClampingScrollPhysics(),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: homeSectionInset(context),
                  ),
                  itemCount: placeholder
                      ? 5
                      : notes.length +
                            _prefix +
                            (loop ? (viewportWidth / _extent).ceil() + 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(width: 16),
                  itemBuilder: (context, i) => _ReaderNoteCard(
                    key: ValueKey(
                      'reader-note-card-${placeholder ? 'placeholder-$i' : '${notes[(i - _prefix) % notes.length].id}-$i'}',
                    ),
                    width: cardWidth,
                    height: cardHeight,
                    note: placeholder
                        ? null
                        : notes[(i - _prefix) % notes.length],
                    animationEnabled: widget.autoplayEnabled,
                    onNote: widget.onNote,
                    onUser: widget.onUser,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReaderNoteCard extends StatelessWidget {
  const _ReaderNoteCard({
    super.key,
    required this.width,
    required this.height,
    required this.note,
    required this.animationEnabled,
    required this.onNote,
    required this.onUser,
  });

  final double width, height;
  final ReaderNote? note;
  final bool animationEnabled;
  final ValueChanged<ReaderNote> onNote;
  final ValueChanged<String> onUser;

  @override
  Widget build(BuildContext context) {
    final item = note;
    return SizedBox(
      key: ValueKey('reader-note-card-size-${item?.id ?? 'placeholder'}'),
      width: width,
      height: height,
      child: Semantics(
        button: item != null,
        hint: item == null ? null : 'Манганы сэтгэгдлийг нээх',
        label: item == null
            ? 'Сэтгэгдэл ачаалж байна'
            : '${item.displayName}, ${item.mangaTitle}, ${item.comment}',
        child: DecoratedBox(
          decoration: homeCardDecoration(radius: 24).copyWith(
            color: _ReaderNoteColors.background,
            boxShadow: const [
              BoxShadow(
                color: AppColors.homeCardShadow,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(1),
            child: Material(
              color: _ReaderNoteColors.background,
              borderRadius: BorderRadius.circular(23),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: item == null ? null : () => onNote(item),
                child: item == null
                    ? const _ReaderNoteSkeleton()
                    : _ReaderNoteSkinComposition(
                        key: ValueKey('reader-note-skin-${item.id}'),
                        item: item,
                        animationEnabled: animationEnabled,
                        onUser: onUser,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderNoteSkinComposition extends StatefulWidget {
  const _ReaderNoteSkinComposition({
    super.key,
    required this.item,
    required this.animationEnabled,
    required this.onUser,
  });

  final ReaderNote item;
  final bool animationEnabled;
  final ValueChanged<String> onUser;

  @override
  State<_ReaderNoteSkinComposition> createState() =>
      _ReaderNoteSkinCompositionState();
}

class _ReaderNoteSkinCompositionState extends State<_ReaderNoteSkinComposition>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _shimmer;
  bool _foreground = false, _reduced = true;
  bool _tickerEnabled = false, _currentRoute = false;
  bool _fieldReady = false;
  String? _fieldImagePath;
  ImageStream? _fieldImageStream;
  ImageStreamListener? _fieldImageListener;

  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: commentShimmerDuration,
    );
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    activeTabLocation.addListener(_syncAnimation);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _currentRoute = ModalRoute.isCurrentOf(context) != false;
    _resolveFieldImage();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_ReaderNoteSkinComposition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animationEnabled != widget.animationEnabled) {
      _syncAnimation();
    }
  }

  void _resolveFieldImage() {
    final path = commentSkinForId(widget.item.id).assetPath;
    if (path == _fieldImagePath) return;
    final oldListener = _fieldImageListener;
    if (oldListener != null) _fieldImageStream?.removeListener(oldListener);
    _fieldImagePath = path;
    _fieldReady = false;
    final stream = AssetImage(path)
        .resolve(createLocalImageConfiguration(context));
    _fieldImageStream = stream;
    var addingListener = true;
    void setReady(bool ready) {
      if (!mounted || !identical(_fieldImageStream, stream)) return;
      if (_fieldReady == ready) return;
      if (addingListener) {
        _fieldReady = ready;
      } else {
        setState(() => _fieldReady = ready);
      }
      _syncAnimation();
    }

    final listener = ImageStreamListener((image, _) {
      image.dispose();
      setReady(true);
    }, onError: (Object error, StackTrace? stackTrace) => setReady(false));
    _fieldImageListener = listener;
    stream.addListener(listener);
    addingListener = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncAnimation();
  }

  void _syncAnimation() {
    final homeActive =
        activeTabLocation.value == null ||
        activeTabLocation.value == HomeRoutes.home;
    if (!_foreground ||
        !_fieldReady ||
        !widget.animationEnabled ||
        !_tickerEnabled ||
        !_currentRoute ||
        !homeActive ||
        _reduced) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    activeTabLocation.removeListener(_syncAnimation);
    WidgetsBinding.instance.removeObserver(this);
    final fieldListener = _fieldImageListener;
    if (fieldListener != null) {
      _fieldImageStream?.removeListener(fieldListener);
    }
    _shimmer.dispose();
    super.dispose();
  }

  Widget _decoration(Widget child, {Rect sparkleBounds = Rect.zero}) =>
      IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _shimmer,
              builder: (context, child) => _reduced
                  ? child!
                  : CommentShimmer(
                      progress: _shimmer.value,
                      sparkleBounds: sparkleBounds,
                      sparkleScale: 1.35,
                      sweepOpacity: .26,
                      child: child!,
                    ),
              child: child,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final skin = commentSkinForId(widget.item.id);
    return LayoutBuilder(
      builder: (context, bounds) {
        final geometry = _ReaderNoteSkinGeometry.resolve(
          context,
          bounds.biggest,
          widget.item,
          skin,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_fieldReady)
              _decoration(
                CommentSkinField(
                  skin: skin,
                  fallbackColor: _ReaderNoteColors.background,
                ),
              )
            else
              const ColoredBox(color: _ReaderNoteColors.background),
            _ReaderNoteContent(
              item: widget.item,
              onUser: widget.onUser,
              foreground: _fieldReady ? skin.foreground : AppColors.text,
              geometry: geometry,
            ),
            if (!geometry.avatarRect.isEmpty)
              Positioned.fromRect(
                rect: geometry.avatarRect,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: CommentSkinOverlay(
                      skin: skin,
                      part: CommentSkinPart.avatar,
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 8,
              bottom: 8,
              width: 112,
              height: 112,
              child: _decoration(
                CommentSkinOverlay(skin: skin, part: CommentSkinPart.ornament),
                sparkleBounds: const Rect.fromLTWH(0, 0, 112, 112),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReaderNoteCover extends StatelessWidget {
  const _ReaderNoteCover({required this.item});

  final ReaderNote item;

  @override
  Widget build(BuildContext context) {
    final path = item.mangaCoverAssetPath;
    return SizedBox.expand(
      key: ValueKey('reader-note-cover-${item.id}'),
      child: ExcludeSemantics(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [0, .4, 1],
            colors: [Colors.transparent, Color(0x8CFFFFFF), Colors.white],
          ).createShader(bounds),
          child: path == null || path.isEmpty
              ? const _ReaderNoteMissingCover()
              : Image(
                  image: coverImageProvider(path),
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => const _ReaderNoteMissingCover(),
                ),
        ),
      ),
    );
  }
}

class _ReaderNoteMissingCover extends StatelessWidget {
  const _ReaderNoteMissingCover();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: _ReaderNoteColors.background,
    child: Center(
      child: Icon(
        Icons.menu_book_rounded,
        size: 28,
        color: _ReaderNoteColors.secondary,
      ),
    ),
  );
}

class _ReaderNoteLayout extends StatelessWidget {
  const _ReaderNoteLayout({required this.content, required this.cover});

  final Widget content, cover;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final coverWidth = math.min(
        constraints.maxHeight * 2 / 3,
        constraints.maxWidth * .42,
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
              child: content,
            ),
          ),
          SizedBox(width: coverWidth, child: cover),
        ],
      );
    },
  );
}

class _ReaderNoteSkeleton extends StatelessWidget {
  const _ReaderNoteSkeleton();

  @override
  Widget build(BuildContext context) => const _ReaderNoteLayout(
    cover: SkeletonBar(
      key: ValueKey('reader-note-skeleton-cover'),
      width: double.infinity,
      height: double.infinity,
    ),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipOval(child: SkeletonBar(width: 32, height: 32)),
            SizedBox(width: 8),
            Expanded(child: SkeletonBar(width: 80, height: 10)),
          ],
        ),
        SizedBox(height: 20),
        SkeletonBar(width: double.infinity, height: 11),
        SizedBox(height: 8),
        SkeletonBar(width: 110, height: 11),
      ],
    ),
  );
}

class _ReaderNoteContent extends StatelessWidget {
  const _ReaderNoteContent({
    required this.item,
    required this.onUser,
    required this.foreground,
    required this.geometry,
  });

  final ReaderNote item;
  final ValueChanged<String> onUser;
  final Color foreground;
  final _ReaderNoteSkinGeometry geometry;

  @override
  Widget build(BuildContext context) => _ReaderNoteLayout(
    cover: _ReaderNoteCover(item: item),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  key: ValueKey('reader-note-avatar-${item.id}'),
                  onTap: () => onUser(item.userId),
                  customBorder: const CircleBorder(),
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.zero,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.homeCardBorder),
                      ),
                      child:
                          item.avatarAssetPath == null ||
                              item.avatarAssetPath!.isEmpty
                          ? const SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                Icons.person_rounded,
                                size: 24,
                                color: _ReaderNoteColors.secondary,
                              ),
                            )
                          : SizedBox(
                              width: 32,
                              height: 32,
                              child: ClipOval(
                                child: Image(
                                  image: coverImageProvider(
                                    item.avatarAssetPath!,
                                  ),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: _ReaderNoteColors.background,
                                    child: Icon(
                                      Icons.person_rounded,
                                      size: 24,
                                      color: _ReaderNoteColors.secondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _readerNoteNameStyle.copyWith(color: foreground),
                  ),
                  if (item.timeLabel case final String time) ...[
                    const SizedBox(height: 2),
                    Text(
                      time,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _readerNoteTimeStyle.copyWith(
                        color: foreground.withValues(alpha: .72),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: geometry.showComment
              ? Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    width: double.infinity,
                    // The card already announces the complete comment.
                    child: ExcludeSemantics(
                      child: Text(
                        item.comment,
                        style: geometry.commentText.style.copyWith(
                          inherit: false,
                          color: foreground,
                        ),
                        maxLines: geometry.commentMaxLines,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                        textAlign: TextAlign.start,
                        textWidthBasis: TextWidthBasis.parent,
                        textScaler: geometry.commentText.scaler,
                        textDirection: geometry.commentText.direction,
                        locale: geometry.commentText.locale,
                        textHeightBehavior: geometry.commentText.heightBehavior,
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    ),
  );
}

class ReaderAvatar extends StatelessWidget {
  const ReaderAvatar({super.key, this.path, this.size = 48});
  final String? path;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(shape: BoxShape.circle),
    child: ClipOval(
      child: path == null
          ? const ColoredBox(color: AppColors.surface)
          : Image.asset(
              path!,
              fit: BoxFit.cover,
              errorBuilder: (_, error, stack) =>
                  const ColoredBox(color: AppColors.surface),
            ),
    ),
  );
}
