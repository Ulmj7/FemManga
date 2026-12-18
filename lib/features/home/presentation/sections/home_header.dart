import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/app_theme.dart';
import '../../../../core/widgets/app_wordmark.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../home_design.dart';

class HomeHeader extends StatelessWidget {
  static const double height = 80;

  const HomeHeader({
    super.key,
    required this.solid,
    required this.onSearch,
    required this.onProfile,
    this.avatarPath,
    this.profileName = '',
  });
  final bool solid;
  final VoidCallback onSearch, onProfile;
  final String? avatarPath;
  final String profileName;
  @override
  Widget build(BuildContext context) {
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180,
    );
    final sectionInset = homeSectionInset(context);
    final headerInset = sectionInset > 24 ? 24.0 : sectionInset;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: solid ? 14 : 0,
          sigmaY: solid ? 14 : 0,
        ),
        child: AnimatedContainer(
          key: const ValueKey('home-header'),
          duration: duration,
          height: HomeHeader.height,
          padding: EdgeInsets.symmetric(horizontal: headerInset),
          decoration: BoxDecoration(
            color: solid ? AppColors.homeHeaderSurface : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: solid ? AppColors.homeCardBorder : Colors.transparent,
              ),
            ),
            boxShadow: solid
                ? const [
                    BoxShadow(
                      color: Color(0x3D000000),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ]
                : const [],
          ),
          child: Row(
            children: [
              // One word, like the sign-in screen.
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Align(
                    alignment: Alignment.centerLeft,
                    child: AppWordmark(),
                  ),
                ),
              ),
              _HomeHeaderAction(
                tooltip: 'Хайх',
                onPressed: onSearch,
                iconPath: 'assets/icons/figma/search.svg',
              ),
              const SizedBox(width: 4),
              _HomeHeaderAction(
                tooltip: 'Миний бүртгэл',
                onPressed: onProfile,
                iconPath: 'assets/icons/figma/profile.svg',
                child: UserAvatar(
                  avatarPath ?? '',
                  size: 32,
                  fallbackLabel: profileName.isEmpty ? '?' : profileName,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeHeaderAction extends StatelessWidget {
  const _HomeHeaderAction({
    required this.tooltip,
    required this.onPressed,
    required this.iconPath,
    this.child,
  });

  final String tooltip, iconPath;
  final VoidCallback onPressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: .04),
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.homeCardBorder),
      ),
      child: InkResponse(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: child ?? SvgPicture.asset(iconPath, width: 22, height: 22),
          ),
        ),
      ),
    ),
  );
}
