import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';

double homeSectionInset(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= 1024) return 32;
  if (width >= 768) return 28;
  return 20;
}

class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({
    super.key,
    required this.title,
    this.onMore,
    this.showAccent = true,
  });

  final String title;
  final VoidCallback? onMore;
  final bool showAccent;

  @override
  Widget build(BuildContext context) {
    final inset = homeSectionInset(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Row(
        children: [
          if (showAccent) ...[
            Container(
              width: 3,
              height: 18,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.goldLight, AppColors.gold],
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x4DC5A059), blurRadius: 8),
                ],
              ),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.heading,
                  fontSize: 18,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.2,
                ),
              ),
            ),
          ),
          if (onMore != null) ...[
            const SizedBox(width: 12),
            TextButton(
              onPressed: onMore,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.muted,
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                minimumSize: const Size(44, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Бүгдийг үзэх',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(width: 3),
                  Icon(Icons.arrow_forward_ios_rounded, size: 11),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

BoxDecoration homeCardDecoration({double radius = 18}) => BoxDecoration(
  color: AppColors.raised,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: AppColors.homeCardBorder),
  boxShadow: const [
    BoxShadow(
      color: AppColors.homeCardShadow,
      blurRadius: 18,
      offset: Offset(0, 8),
    ),
  ],
);

class HomeMissingCover extends StatelessWidget {
  const HomeMissingCover({super.key, this.label = 'Manga cover алга'});

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.raised, AppColors.surface],
        ),
      ),
      child: Center(
        child: Icon(Icons.menu_book_rounded, color: AppColors.muted, size: 34),
      ),
    ),
  );
}
