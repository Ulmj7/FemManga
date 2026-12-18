import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/profile_cosmetic.dart';

extension CosmeticCategory on ProfileCosmeticType {
  String get label => switch (this) {
    ProfileCosmeticType.avatarDecoration => 'Аватар',
    ProfileCosmeticType.nameplate => 'Нэр',
    ProfileCosmeticType.profileFrame => 'Хүрээ',
    ProfileCosmeticType.profileEffect => 'Эффект',
    ProfileCosmeticType.profileBackground => 'Дэвсгэр',
  };

  IconData get icon => switch (this) {
    ProfileCosmeticType.avatarDecoration => Icons.face_retouching_natural,
    ProfileCosmeticType.nameplate => Icons.title_rounded,
    ProfileCosmeticType.profileFrame => Icons.crop_free_rounded,
    ProfileCosmeticType.profileEffect => Icons.auto_awesome_rounded,
    ProfileCosmeticType.profileBackground => Icons.wallpaper_outlined,
  };
}

/// A lazy, static picker: animation is reserved for the single live preview.
class CosmeticPicker extends StatelessWidget {
  const CosmeticPicker({
    super.key,
    required this.catalog,
    required this.state,
    required this.loadout,
    required this.category,
    required this.onCategoryChanged,
    required this.onSelected,
    this.expanded = false,
  });

  final List<ProfileCosmetic> catalog;
  final ProfileUserState state;
  final ProfileLoadout loadout;
  final ProfileCosmeticType category;
  final ValueChanged<ProfileCosmeticType> onCategoryChanged;
  final ValueChanged<ProfileCosmetic> onSelected;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final categories = ProfileCosmeticType.values.where(
      (type) => catalog.any((item) => item.type == type),
    );
    final items = catalog.where((item) => item.type == category).toList();
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardHeight = 122.0 + 60 * (scale - 1).clamp(0, 3);
    Widget tile(int index) {
      final item = items[index];
      final selected = loadout.idFor(item.type) == item.id;
      final price = state.owns(item.id)
          ? 'Таны'
          : item.price == 0
          ? 'Үнэгүй'
          : '${item.price} COIN';
      return Semantics(
        button: true,
        selected: selected,
        label: '${item.name}, $price',
        child: Tooltip(
          message: item.name,
          excludeFromSemantics: true,
          child: Material(
            color: selected ? AppColors.raised : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: selected ? AppColors.gold : AppColors.fieldBorder,
                width: selected ? 1.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('cosmetic-${item.id}'),
              onTap: () => onSelected(item),
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(
                            item.id.endsWith('.none')
                                ? Icons.block_rounded
                                : item.type.icon,
                            size: 24,
                            color: selected
                                ? AppColors.goldLight
                                : AppColors.text,
                          ),
                          if (selected)
                            const Icon(
                              Icons.check_circle,
                              size: 18,
                              color: AppColors.gold,
                            ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        price,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final choices = items.isEmpty
        ? const Center(child: Text('Чимэглэл алга.'))
        : expanded
        ? GridView.builder(
            key: ValueKey('cosmetic-grid-${category.name}'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220 * scale,
              mainAxisExtent: cardHeight,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: items.length,
            itemBuilder: (_, index) => tile(index),
          )
        : ListView.separated(
            key: ValueKey('cosmetic-strip-${category.name}'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, index) =>
                SizedBox(width: 140 * scale, child: tile(index)),
          );
    return Column(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              for (final type in categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('cosmetic-category-${type.name}'),
                    selected: category == type,
                    showCheckmark: false,
                    side: BorderSide(
                      color: category == type
                          ? AppColors.gold
                          : AppColors.fieldBorder,
                    ),
                    avatar: Icon(type.icon, size: 18),
                    label: Text(type.label),
                    onSelected: (_) => onCategoryChanged(type),
                  ),
                ),
            ],
          ),
        ),
        if (expanded)
          Expanded(child: choices)
        else
          SizedBox(height: cardHeight + 12, child: choices),
      ],
    );
  }
}
