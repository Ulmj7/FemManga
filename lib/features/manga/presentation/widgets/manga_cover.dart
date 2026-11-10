import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/manga.dart';

class MangaCover extends StatelessWidget {
  const MangaCover({super.key, required this.manga, this.borderRadius = 10});

  final Manga manga;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isNetworkImage =
        manga.coverPath.startsWith('https://') ||
        manga.coverPath.startsWith('http://');
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: manga.coverPath.isEmpty
          ? const _MissingCover()
          : isNetworkImage
          ? Image.network(
              manga.coverPath,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const _MissingCover(),
            )
          : Image.asset(
              manga.coverPath,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const _MissingCover(),
            ),
    );
  }
}

class _MissingCover extends StatelessWidget {
  const _MissingCover();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5C374A), AppColors.socialButton],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.auto_stories_outlined,
          color: AppColors.gold,
          size: 30,
        ),
      ),
    );
  }
}
