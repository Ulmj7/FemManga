import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../catalog.dart';
import '../entitlements.dart';
import '../theme/app_colors.dart';

/// Space a page must leave at its bottom for the shell's floating tab bar: the
/// 50dp pill, lifted 8dp above a bottom margin of at least 12dp (or the system
/// inset when that is larger). Mirrors `_FloatingTabBar` in
/// `app/shell/app_shell.dart`.
double shellBarClearance(BuildContext context) =>
    math.max(MediaQuery.paddingOf(context).bottom, 12.0) + 58;

/// [shellBarClearance] for a modal sheet: the tab bar overlaps it, except with
/// the keyboard up, which pushes the sheet clear of the bar.
double sheetBarClearance(BuildContext context) =>
    MediaQuery.viewInsetsOf(context).bottom > 0
    ? 0
    : shellBarClearance(context);

Duration motion(BuildContext context, [int ms = 300]) =>
    Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : ms);

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.title,
    this.message, {
    super.key,
    this.action,
    this.icon = Icons.auto_stories_outlined,
  });
  final String title, message;
  final Widget? action;
  final IconData icon;
  // Spans the available width so the text is centred on the screen, not
  // within its own longest line, even when a page uses it as its whole body.
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 24),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 24), action!],
        ],
      ),
    ),
  );
}

class Cover extends StatelessWidget {
  const Cover(this.media, {super.key, this.width = 96});
  final MediaRef? media;
  final double width;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: MediaImage(media, fit: BoxFit.cover),
      ),
    ),
  );
}

class MediaImage extends StatelessWidget {
  const MediaImage(
    this.media, {
    super.key,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.cacheWidth,
    this.cacheHeight,
  });
  final MediaRef? media;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final int? cacheWidth;
  final int? cacheHeight;
  @override
  Widget build(BuildContext context) {
    Widget placeholder() => const ColoredBox(
      color: AppColors.raised,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          semanticLabel: 'Зураг байхгүй',
        ),
      ),
    );
    if (media == null) return placeholder();
    return media!.asset
        ? Image.asset(
            media!.location,
            fit: fit,
            alignment: alignment,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            errorBuilder: (_, _, _) => placeholder(),
          )
        : Image.network(
            media!.location,
            fit: fit,
            alignment: alignment,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            errorBuilder: (_, _, _) => placeholder(),
          );
  }
}

Future<T?> appSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle(duration: motion(context)),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: child,
          ),
        ),
      ),
    );

void accessSheet(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  appSheet(
    context,
    Consumer(
      builder: (sheet, ref, _) {
        final location = ref.watch(lockedChapterActionProvider);
        return EmptyState(
          'Энэ бүлэг түгжээтэй',
          ref.watch(lockedChapterHintProvider),
          icon: Icons.lock_outline,
          action: location == null || router == null
              ? null
              : FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    router.push(location);
                  },
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: const Text('Premium эрх авах'),
                ),
        );
      },
    ),
  );
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}
