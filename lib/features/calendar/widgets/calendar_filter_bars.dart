import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../calendar_routes.dart';

/// Section pills and weekday pills at the top of the Calendar tab.
class CalendarSectionBar extends StatelessWidget {
  const CalendarSectionBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final CalendarSection selected;
  final ValueChanged<CalendarSection> onSelected;

  /// The pills, left to right: reorder the lines to reorder the pills.
  static const _items = [
    (CalendarSection.all, 'Бүгд', Icons.dashboard_rounded),
    (CalendarSection.schedule, 'Хувиарь', Icons.calendar_month_rounded),
    (CalendarSection.recommended, 'Санал болгох', Icons.favorite_rounded),
    (CalendarSection.latestChapters, 'Сүүлд орсон бүлэг', Icons.update_rounded),
    (
      CalendarSection.newReleases,
      'Шинэ гаргалт',
      Icons.notifications_active_rounded,
    ),
    (CalendarSection.completed, 'Дууссан', Icons.star_rounded),
  ];

  /// Just the buttons: no strip, outline or shadow around them. Each one is its
  /// own pill, and the gold glow of the selected one is allowed to spill past
  /// the row instead of being clipped.
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 8,
      children: [
        for (final item in _items)
          GlassPillButton(
            label: item.$2,
            icon: item.$3,
            selected: selected == item.$1,
            onTap: () => onSelected(item.$1),
          ),
      ],
    ),
  );
}

class WeekdayBar extends StatelessWidget {
  const WeekdayBar({
    super.key,
    required this.selected,
    required this.weekdays,
    required this.onSelected,
  });

  final int selected;
  final List<String> weekdays;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final day in weekdays.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: GlassPillButton(
              label: day.$2,
              selected: selected == day.$1 + 1,
              onTap: () => onSelected(day.$1 + 1),
              compact: true,
            ),
          ),
      ],
    ),
  );
}

class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final bool selected, compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected
                ? const [AppColors.goldLight, AppColors.gold]
                : [
                    Colors.white.withValues(alpha: .09),
                    Colors.white.withValues(alpha: .025),
                  ],
          ),
          border: Border.all(
            color: selected
                ? AppColors.goldLight
                : Colors.white.withValues(alpha: .12),
          ),
          borderRadius: BorderRadius.circular(28),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: .3),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 14 : 15,
              vertical: compact ? 9 : 11,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? Colors.white : AppColors.gold,
                  ),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
