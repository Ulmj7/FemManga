import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog.dart';
import '../../../core/widgets/app_svg_icon.dart';
import '../../../core/episode_like.dart';
import '../../../core/catalog_loader.dart';
import '../../../core/network/api_failure.dart';

/// Commits a desired state with PUT. Server counts are never guessed locally.
class EpisodeLikeButton extends ConsumerStatefulWidget {
  const EpisodeLikeButton({
    super.key,
    required this.seriesId,
    required this.chapter,
    this.foreground,
  });
  final String seriesId;
  final ChapterSummary chapter;
  final Color? foreground;
  @override
  ConsumerState<EpisodeLikeButton> createState() => _EpisodeLikeButtonState();
}

class _EpisodeLikeButtonState extends ConsumerState<EpisodeLikeButton> {
  bool _pending = false;
  EpisodeLike? _ack;
  int _generation = 0;

  @override
  void didUpdateWidget(covariant EpisodeLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changedChapter =
        oldWidget.seriesId != widget.seriesId ||
        oldWidget.chapter.id != widget.chapter.id;
    if (changedChapter ||
        oldWidget.chapter.hasLiked != widget.chapter.hasLiked ||
        oldWidget.chapter.likes != widget.chapter.likes) {
      _ack = null;
    }
    if (changedChapter) {
      _generation++;
      _pending = false;
    }
  }

  Future<void> _submit() async {
    final loader = ref.read(catalogLoaderProvider);
    if (_pending || loader == null) return;
    final generation = _generation;
    setState(() => _pending = true);
    try {
      final ack = await loader.setEpisodeLiked(
        widget.seriesId,
        widget.chapter.id,
        !(_ack?.liked ?? widget.chapter.hasLiked),
      );
      if (mounted && generation == _generation) {
        setState(() => _ack = ack);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _pending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _ack?.likeCount ?? widget.chapter.likes;
    final liked = _ack?.liked ?? widget.chapter.hasLiked;
    final foreground = liked ? const Color(0xFFFB7185) : widget.foreground;
    final label = liked ? 'Таалагдсаныг болих' : 'Таалагдлаа';
    return Semantics(
      button: true,
      toggled: liked,
      label: count == null ? label : '$label · $count',
      child: Tooltip(
        message: label,
        child: TextButton(
          key: const ValueKey('episode-like-button'),
          onPressed: _pending ? null : _submit,
          style: TextButton.styleFrom(
            foregroundColor: foreground,
            minimumSize: const Size(44, 48),
            padding: const EdgeInsets.symmetric(horizontal: 2),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_pending)
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foreground,
                    ),
                  )
                else
                  AppSvgIcon(
                    liked ? AppIconAssets.likeFilled : AppIconAssets.like,
                    color:
                        foreground ?? Theme.of(context).colorScheme.onSurface,
                    size: 20,
                  ),
                if (count != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
