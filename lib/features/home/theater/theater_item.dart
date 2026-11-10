import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';

@immutable
class TheaterItem {
  const TheaterItem({
    required this.id,
    required this.title,
    this.posterAssetPath,
    this.fallbackColorFrom = AppColors.raised,
    this.fallbackColorTo = AppColors.surface,
  });

  final String id;
  final String title;
  final String? posterAssetPath;
  final Color fallbackColorFrom;
  final Color fallbackColorTo;
}

// Replace the null asset paths when the supplied artwork is available.
// These labels are accessibility labels, never printed over the artwork.
const homeTheaterItems = [
  TheaterItem(id: 'preview-1', title: 'Тайзны постер 1'),
  TheaterItem(id: 'preview-2', title: 'Тайзны постер 2'),
  TheaterItem(id: 'preview-3', title: 'Тайзны постер 3'),
];
