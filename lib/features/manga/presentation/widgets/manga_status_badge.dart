import 'package:flutter/material.dart';

import '../../domain/manga.dart';
import '../manga_labels.dart';

class MangaStatusBadge extends StatelessWidget {
  const MangaStatusBadge({super.key, required this.status, this.label});

  final MangaStatus status;

  /// The backend's own status name; the enum only picks the colour.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      MangaStatus.completed => const Color(0xFF5ABCA7),
      MangaStatus.incomplete => const Color(0xFF9A879A),
      MangaStatus.ongoing => const Color(0xFFCBA55F),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label ?? status.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
