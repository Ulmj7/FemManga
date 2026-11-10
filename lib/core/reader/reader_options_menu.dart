import 'package:flutter/material.dart';

import '../theme/manga_detail_theme.dart';
import '../widgets/app_svg_icon.dart';

enum ReaderMenuAction { single, continuous, backgroundAudio, autoScrollSpeed }

class ReaderOptionsMenu extends StatelessWidget {
  /// Shared translucent black used by the reader toolbar and its menu.
  static const backgroundColor = Color(0xB8000000);
  static const _readerMenuPalette = MangaDetailPalette(
    background: backgroundColor,
    surface: backgroundColor,
    accent: Color(0xFFC5A059),
    foreground: Colors.white,
  );

  const ReaderOptionsMenu({
    super.key,
    required this.palette,
    required this.continuous,
    required this.onSelected,
    this.iconColor,
    this.showBackgroundAudio = true,
    this.showAutoScrollSpeed = false,
    this.onOpened,
    this.usePageBackground = false,
  });

  final MangaDetailPalette palette;
  final bool continuous;
  final ValueChanged<ReaderMenuAction> onSelected;
  final Color? iconColor;
  final bool showBackgroundAudio;
  final bool showAutoScrollSpeed;
  final VoidCallback? onOpened;
  final bool usePageBackground;

  @override
  Widget build(BuildContext context) {
    final menuPalette = usePageBackground
        ? MangaDetailPalette(
            background: palette.background,
            surface: palette.background,
            accent: palette.accent,
            foreground: palette.pageForeground,
          )
        : _readerMenuPalette;
    return PopupMenuButton<ReaderMenuAction>(
      tooltip: 'Нэмэлт тохиргоо',
      position: PopupMenuPosition.under,
      offset: const Offset(-8, 2),
      constraints: const BoxConstraints(minWidth: 224, maxWidth: 240),
      color: usePageBackground
          ? palette.background.withValues(alpha: .88)
          : backgroundColor,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: .34),
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: menuPalette.surfaceForeground.withValues(alpha: .08),
        ),
      ),
      onSelected: onSelected,
      onOpened: onOpened,
      itemBuilder: (context) => [
        _readerPopupItem(
          value: ReaderMenuAction.single,
          asset: AppIconAssets.bookOpen,
          label: 'Нэг бүлгээр унших',
          selected: !continuous,
          palette: menuPalette,
        ),
        _readerPopupItem(
          value: ReaderMenuAction.continuous,
          asset: AppIconAssets.layers,
          label: 'Тасралтгүй унших',
          selected: continuous,
          palette: menuPalette,
        ),
        if (showAutoScrollSpeed)
          _readerPopupItem(
            value: ReaderMenuAction.autoScrollSpeed,
            asset: AppIconAssets.gauge,
            label: 'Автомат гүйлгэх хурд',
            selected: false,
            showSelection: false,
            palette: menuPalette,
          ),
        if (showBackgroundAudio) ...[
          PopupMenuDivider(
            height: 9,
            color: menuPalette.surfaceForeground.withValues(alpha: .1),
          ),
          PopupMenuItem<ReaderMenuAction>(
            value: ReaderMenuAction.backgroundAudio,
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(
                  Icons.music_note_rounded,
                  size: 20,
                  color: menuPalette.surfaceForeground.withValues(alpha: .8),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Арын дуу',
                        style: TextStyle(
                          color: menuPalette.surfaceForeground,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Одоогоор дуу байхгүй',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: menuPalette.surfaceForeground.withValues(
                            alpha: .5,
                          ),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.volume_off_outlined,
                  size: 19,
                  color: menuPalette.surfaceForeground.withValues(alpha: .36),
                ),
              ],
            ),
          ),
        ],
      ],
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Icon(
            Icons.more_vert,
            color: iconColor ?? palette.pageForeground,
            size: 24,
          ),
        ),
      ),
    );
  }
}

PopupMenuItem<ReaderMenuAction> _readerPopupItem({
  required ReaderMenuAction value,
  required String asset,
  required String label,
  required bool selected,
  required MangaDetailPalette palette,
  bool showSelection = true,
}) => PopupMenuItem<ReaderMenuAction>(
  value: value,
  height: 46,
  padding: const EdgeInsets.symmetric(horizontal: 14),
  child: Row(
    children: [
      AppSvgIcon(
        asset,
        size: 20,
        color: selected
            ? MangaDetailPalette.inkOn(
                palette.surface,
                preferred: palette.accent,
              )
            : palette.surfaceForeground.withValues(alpha: .8),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            color: palette.surfaceForeground,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
      if (showSelection)
        AppSvgIcon(
          selected ? AppIconAssets.check : AppIconAssets.circle,
          size: 18,
          color: selected
              ? MangaDetailPalette.inkOn(
                  palette.surface,
                  preferred: palette.accent,
                )
              : palette.surfaceForeground.withValues(alpha: .34),
        ),
    ],
  ),
);
