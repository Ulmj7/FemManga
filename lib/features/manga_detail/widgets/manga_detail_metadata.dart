import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/theme/manga_detail_theme.dart';

class MangaDetailMetadata extends StatelessWidget {
  const MangaDetailMetadata({
    super.key,
    required this.manga,
    required this.palette,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) {
    final roles = <({IconData icon, String label, String value})>[
      if (manga.translator case final value?)
        (icon: Icons.translate, label: 'Орчуулагч', value: value),
      if (manga.editor case final value?)
        (icon: Icons.draw_outlined, label: 'Эдитор', value: value),
      if (manga.typesetter case final value?)
        (icon: Icons.layers_outlined, label: 'Өрөгч', value: value),
    ];
    if (roles.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          for (final role in roles)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: palette.accent.withValues(alpha: .12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(role.icon, color: palette.accent, size: 19),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            role.label,
                            maxLines: 1,
                            style: TextStyle(
                              color: palette.foreground.withValues(alpha: .7),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            role.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.foreground,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
