import 'package:flutter/material.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../domain/manga.dart';
import '../../../domain/manga_filter.dart';
import '../../manga_labels.dart';

class MangaFilterPanel extends StatelessWidget {
  const MangaFilterPanel({
    super.key,
    required this.filter,
    required this.onStatusChanged,
    required this.onGenreToggled,
    required this.onClear,
  });

  final MangaFilter filter;
  final ValueChanged<MangaStatusFilter> onStatusChanged;
  final ValueChanged<MangaGenre> onGenreToggled;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasFilters =
        filter.status != MangaStatusFilter.all || filter.genres.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: [
            const Text(
              'Шүүлтүүр',
              style: TextStyle(
                color: AppColors.heading,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton(
              onPressed: hasFilters ? onClear : null,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.text.withValues(alpha: 0.4),
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Цэвэрлэх'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const _SectionHeading('Төлөв'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final status in MangaStatusFilter.values)
              _FilterOption(
                label: status.label,
                selected: filter.status == status,
                onPressed: () => onStatusChanged(status),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const _SectionHeading('Төрөл'),
        const SizedBox(height: 6),
        Text(
          'Сонгосон бүх төрлийг агуулсан манга харагдана.',
          style: TextStyle(
            color: AppColors.text.withValues(alpha: 0.7),
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final genre in MangaGenre.values)
              _FilterOption(
                label: genre.label,
                selected: filter.genres.contains(genre),
                onPressed: () => onGenreToggled(genre),
              ),
          ],
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: AppColors.heading,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _FilterOption extends StatelessWidget {
  const _FilterOption({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(12));

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.gold : AppColors.socialButton,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? AppColors.gold : AppColors.fieldBorder,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? AppColors.buttonText : AppColors.heading,
                  fontSize: 13,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
