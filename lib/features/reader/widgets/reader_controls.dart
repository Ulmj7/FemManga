import 'package:flutter/material.dart';

import '../../../core/catalog.dart';

import '../../../core/widgets.dart';

/// Buttons used in the reader's top bar and bottom control bar.
class ReaderToolbarButton extends StatelessWidget {
  const ReaderToolbarButton({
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

class ReaderCompactAction extends StatelessWidget {
  const ReaderCompactAction({
    super.key,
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

class ReaderCommentAction extends StatelessWidget {
  const ReaderCommentAction({
    super.key,
    required this.count,
    required this.onPressed,
  });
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

/// Shows "Бүлэг 12 / 40"; tapping it opens the [ReaderChapterPicker].
class ReaderChapterButton extends StatelessWidget {
  const ReaderChapterButton({
    super.key,
    required this.chapter,
    required this.total,
    required this.onPressed,
  });

  final ChapterSummary chapter;
  final int total;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Бүлэг сонгох',
    child: InkWell(
      onTap: onPressed,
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
                    text: chapter.numberLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextSpan(
                    text: ' / $total',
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
  );
}
