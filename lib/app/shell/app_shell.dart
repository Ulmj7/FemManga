import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/media/media_player.dart';
import '../../core/router/active_tab.dart';
import '../../core/router/floating_tab_layout.dart';
import '../../features/manga/manga_routes.dart';
import '../../features/reels/reels_routes.dart';

/// Bottom-navigation shell; tabs come from the tab modules.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell, required this.destinations});
  final StatefulNavigationShell shell;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final hideNavigation =
        path.contains('/manga/') || path == MangaRoutes.catalog;
    final segments = path.split('/').where((segment) => segment.isNotEmpty);
    final tabLocation = segments.isEmpty ? '/' : '/${segments.first}';
    if (activeTabLocation.value != tabLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        MediaFocus.pauseAll();
        activeTabLocation.value = tabLocation;
      });
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          shell,
          if (!hideNavigation)
            Positioned(
              left: 0,
              right: 0,
              bottom: FloatingTabLayout.bottomOffset,
              child: _FloatingTabBar(
                blendBackgroundColor: path == ReelsRoutes.reels
                    ? AppColors.reelBackground
                    : null,
                destinations: destinations,
                selectedIndex: shell.currentIndex,
                onSelected: (index) {
                  MediaFocus.pauseAll();
                  shell.goBranch(
                    index,
                    initialLocation: index == shell.currentIndex,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _FloatingTabBar extends StatelessWidget {
  const _FloatingTabBar({
    this.blendBackgroundColor,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavigationDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Color? blendBackgroundColor;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(
      16,
      0,
      16,
      FloatingTabLayout.minimumBottomPadding,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final navigationWidth = constraints.maxWidth
            .clamp(0.0, 440.0)
            .toDouble();
        return Center(
          heightFactor: 1,
          child: SizedBox(
            key: const ValueKey('floating-tab-bar'),
            width: navigationWidth,
            height: FloatingTabLayout.height,
            child: _GlassSurface(
              radius: 32,
              blendBackgroundColor: blendBackgroundColor,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: LayoutBuilder(
                  builder: (context, inner) => Stack(
                    children: [
                      AnimatedPositioned(
                        duration: Duration(
                          milliseconds: MediaQuery.disableAnimationsOf(context)
                              ? 0
                              : 240,
                        ),
                        curve: Curves.easeOutCubic,
                        left:
                            inner.maxWidth /
                            destinations.length *
                            selectedIndex,
                        top: 0,
                        bottom: 0,
                        width: inner.maxWidth / destinations.length,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: blendBackgroundColor == null
                                ? const Color(0x1FFFFFFF)
                                : Colors.white.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final entry in destinations.indexed)
                            Expanded(
                              child: _TabButton(
                                label: entry.$2.label,
                                icon: entry.$1 == selectedIndex
                                    ? entry.$2.selectedIcon ?? entry.$2.icon
                                    : entry.$2.icon,
                                selected: entry.$1 == selectedIndex,
                                neutralFeedback: blendBackgroundColor != null,
                                onTap: () => onSelected(entry.$1),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _GlassSurface extends StatelessWidget {
  const _GlassSurface({
    required this.radius,
    required this.child,
    this.blendBackgroundColor,
  });

  final double radius;
  final Widget child;
  final Color? blendBackgroundColor;

  @override
  Widget build(BuildContext context) {
    final background = blendBackgroundColor;
    if (background != null) {
      return Material(
        key: const ValueKey('tab-blended-surface'),
        color: background,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x29000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            key: const ValueKey('tab-glass-surface'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              color: AppColors.surface.withValues(alpha: .62),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const IgnorePointer(
                  key: ValueKey('tab-glass-highlight'),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [Color(0x14FFFFFF), Color(0x00FFFFFF)],
                      ),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    this.selected = false,
    this.onTap,
    this.neutralFeedback = false,
  });

  final String label;
  final Widget icon;
  final bool selected;
  final VoidCallback? onTap;
  final bool neutralFeedback;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: Tooltip(
      message: label,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        splashColor: neutralFeedback ? const Color(0x14FFFFFF) : null,
        highlightColor: neutralFeedback ? const Color(0x0AFFFFFF) : null,
        focusColor: neutralFeedback ? const Color(0x1FFFFFFF) : null,
        hoverColor: neutralFeedback ? const Color(0x0FFFFFFF) : null,
        child: Center(
          child: SizedBox(
            height: 52,
            width: double.infinity,
            child: IconTheme(
              data: const IconThemeData(size: 24, color: Colors.white),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: neutralFeedback
                      ? ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            Colors.white.withValues(alpha: selected ? 1 : .6),
                            BlendMode.srcIn,
                          ),
                          child: icon,
                        )
                      : icon,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
