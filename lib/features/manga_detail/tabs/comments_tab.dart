import 'package:flutter/material.dart';

import '../../../core/catalog.dart';
import '../../../core/comments/comment_models.dart';
import '../../../core/comments/comment_sheet.dart';
import '../../../core/comments/comments_service.dart';
import '../../../core/comments/live_comments.dart';
import '../../../core/theme/manga_detail_theme.dart';

/// "Сэтгэгдэл" tab: the series comment thread.
class CommentsTab extends StatefulWidget {
  const CommentsTab({
    super.key,
    required this.manga,
    required this.palette,
    required this.onReply,
    required this.onEdit,
    required this.currentUserId,
    this.service,
    this.onLiveReply,
    this.onLiveEdit,
  });

  final MangaDetailData manga;
  final MangaDetailPalette palette;
  final void Function(String key, String author) onReply;
  final ValueChanged<CommentEdit> onEdit;
  final String currentUserId;

  /// When set, comments come from the server instead of this session.
  final CommentsService? service;
  final ValueChanged<ApiComment>? onLiveReply, onLiveEdit;

  @override
  State<CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends State<CommentsTab> {
  @override
  void initState() {
    super.initState();
    CommentSession.revision.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CommentSession.revision.removeListener(_refresh);
    super.dispose();
  }

  CommentSheetStyle get commentStyle => CommentSheetStyle(
    background: widget.palette.background,
    surface: widget.palette.surface,
    accent: widget.palette.accent,
    foreground: widget.palette.foreground,
  );

  String _date(DateTime value) =>
      '${value.year}.${value.month.toString().padLeft(2, '0')}.${value.day.toString().padLeft(2, '0')}';

  String? _avatar(String author) => switch (author) {
    'Саруул' => 'assets/images/comments/saruul.jpg',
    'Номин' => 'assets/images/comments/nomin.jpg',
    'Ану' => 'assets/images/comments/anu.jpg',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    if (widget.service case final service?) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        child: LiveCommentsSection(
          service: service,
          target: CommentTarget.series(widget.manga.id),
          style: commentStyle,
          countBesideTitle: true,
          emptyState: _CommentsEmptyState(palette: widget.palette),
          onReply: widget.onLiveReply ?? (_) {},
          onEdit: widget.onLiveEdit ?? (_) {},
        ),
      );
    }
    final target = 'manga:${widget.manga.id}';
    final local = CommentSession.threads[target] ?? const <LocalComment>[];
    final seeded = [...widget.manga.comments]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final total = seeded.length + local.length;
    final seededCards = [
      for (final comment in seeded)
        CommentFeedCard(
          key: ValueKey('seed:${comment.author}:${comment.createdAt}'),
          author: comment.author,
          text: comment.text,
          dateLabel: _date(comment.createdAt),
          chapterLabel: comment.chapterLabel,
          likes: comment.likes,
          dislikes: comment.dislikes,
          replies: comment.replies,
          replyItems: comment.replyItems,
          avatarAsset: _avatar(comment.author),
          interactionKey:
              'manga:${widget.manga.id}:${comment.author}:${comment.createdAt.millisecondsSinceEpoch}',
          interactive: true,
          onReply: (key) => widget.onReply(key, comment.author),
          onEdit: widget.onEdit,
          currentUserId: widget.currentUserId,
          style: commentStyle,
        ),
    ];
    final localCards = [
      for (var i = local.length - 1; i >= 0; i--)
        CommentFeedCard(
          key: ValueKey(CommentSession.commentKey(target, local[i])),
          author: local[i].author ?? 'Та',
          avatarAsset: local[i].avatarPath,
          text: local[i].text,
          dateLabel: 'Дөнгөж сая',
          spoiler: local[i].spoiler,
          showMetrics: false,
          interactionKey: CommentSession.commentKey(target, local[i]),
          onReply: (key) => widget.onReply(key, local[i].author ?? 'Та'),
          localComment: local[i],
          commentTarget: target,
          currentUserId: widget.currentUserId,
          onEdit: widget.onEdit,
          interactive: true,
          style: commentStyle,
        ),
    ];
    final cards = [...localCards, ...seededCards];
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Сэтгэгдэл',
                style: TextStyle(
                  color: widget.palette.foreground,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              CommentCountBadge(label: '$total', style: commentStyle),
            ],
          ),
          const SizedBox(height: 14),
          if (cards.isEmpty)
            _CommentsEmptyState(palette: widget.palette)
          else
            Column(
              children: [
                for (var i = 0; i < cards.length; i++) ...[cards[i]],
              ],
            ),
        ],
      ),
    );
  }
}

class _CommentsEmptyState extends StatelessWidget {
  const _CommentsEmptyState({required this.palette});

  final MangaDetailPalette palette;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
    child: Text(
      'Одоогоор коммент байхгүй байна. Та анхны комментийг үлдээгээрэй!',
      textAlign: TextAlign.center,
      style: TextStyle(
        color: palette.textOn(palette.background, opacity: .65),
        fontSize: 14,
        height: 1.6,
      ),
    ),
  );
}
