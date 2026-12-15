import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';

@immutable
class TheaterItem {
  const TheaterItem({
    required this.id,
    required this.title,
    this.posterAssetPath,
    this.placeholder = false,
    this.fallbackColorFrom = AppColors.raised,
    this.fallbackColorTo = AppColors.surface,
  });

  final String id;
  final String title;
  final String? posterAssetPath;
  final bool placeholder;
  final Color fallbackColorFrom;
  final Color fallbackColorTo;
}

const homeTheaterItems = [
  TheaterItem(id: 'preview', title: 'Онцлох бүтээл', placeholder: true),
];
