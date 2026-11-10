import 'package:flutter/material.dart';

import '../../../../core/catalog.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';

/// One community in the Chat list: a round cover and the manhwa's name, with
/// an unread count only when there is something to read.
class CommunityTile extends StatelessWidget {
  const CommunityTile({
    super.key,
    required this.title,
    required this.cover,
    required this.isLocked,
    this.unread = 0,
    this.onTap,
  });

  final String title;
  final MediaRef? cover;

  /// A premium community the viewer has no subscription for.
  final bool isLocked;

  final int unread;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: [
      title,
      if (isLocked) 'Түгжээтэй',
      if (unread > 0) '$unread шинэ мессеж',
    ].join('. '),
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              CommunityAvatar(cover, size: avatarSize, isLocked: isLocked),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
              if (unread > 0) ...[
                const SizedBox(width: 12),
                _UnreadBadge(unread),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  /// Wide enough to read the face, small enough to stay a list row. Also the
  /// inset the list's separators start from.
  static const avatarSize = 60.0;
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 7),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.gold,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      count > 99 ? '99+' : '$count',
      style: const TextStyle(
        color: AppColors.buttonText,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// A manhwa cover cut to a circle. Framed, the ring is the app's gold recipe,
/// so an open community reads as lit and a locked one as switched off. Unframed
/// it is just the picture.
class CommunityAvatar extends StatelessWidget {
  const CommunityAvatar(
    this.cover, {
    super.key,
    this.size = CommunityTile.avatarSize,
    this.isLocked = false,
    this.framed = true,
  });

  final MediaRef? cover;
  final double size;
  final bool isLocked;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final picture = ClipOval(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Posters carry the face at the top and the title lettering at the
          // bottom, so crop from the top.
          MediaImage(
            cover,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.9),
            cacheWidth: (size * 3).round(),
          ),
          if (isLocked) const ColoredBox(color: Color(0x8C020617)),
        ],
      ),
    );
    if (!framed) return SizedBox.square(dimension: size, child: picture);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isLocked ? AppColors.fieldBorder : null,
              gradient: isLocked
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.goldShadow,
                        AppColors.gold,
                        AppColors.goldLight,
                        AppColors.gold,
                        AppColors.goldShadow,
                      ],
                      stops: [0, .3, .5, .7, 1],
                    ),
            ),
            child: Padding(padding: EdgeInsets.all(size / 28), child: picture),
          ),
          if (isLocked && size >= 48)
            Positioned(
              right: -2,
              bottom: -2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.fieldBorder),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.lock_outline,
                    size: 12,
                    color: AppColors.gold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Communities are large enough that the exact figure is noise: `12480`
/// renders as `12 мянга`.
String formatMemberCount(int count) {
  if (count < 1000) return '$count';
  final thousands = count / 1000;
  final label = thousands >= 10
      ? thousands.round().toString()
      : thousands.toStringAsFixed(1);
  return '$label мянга';
}
