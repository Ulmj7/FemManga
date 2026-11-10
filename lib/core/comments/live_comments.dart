import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../network/api_failure.dart';
import '../widgets.dart';
import 'comment_date_label.dart';
import 'comment_models.dart';
import 'comment_sheet.dart';
import 'comments_service.dart';

export 'comment_date_label.dart' show commentDateLabel;

void _showFailure(BuildContext context, Object error) {
  final message = error is ApiFailure
      ? error.message
      : 'Үйлдэл амжилтгүй боллоо. Дахин оролдоно уу.';
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// The comments of one target, loaded from the server: header, states and
/// pages. The host supplies what happens on reply and edit, because only the
/// host owns the composer.
class LiveCommentsSection extends StatefulWidget {
  const LiveCommentsSection({
    super.key,
    required this.service,
    required this.target,
    required this.style,
    required this.onReply,
    required this.onEdit,
    this.title = 'Сэтгэгдэл',
    this.titleSize = 18,
    this.showTitle = true,
    this.countBesideTitle = false,
    this.emptyState,
    this.now,
  });

  final CommentsService service;
  final CommentTarget target;
  final CommentSheetStyle style;
  final ValueChanged<ApiComment> onReply, onEdit;
  final String title;
  final double titleSize;
  final bool showTitle;
  final bool countBesideTitle;
  final Widget? emptyState;

  /// Test seam for relative dates.
  final DateTime Function()? now;

  @override
  State<LiveCommentsSection> createState() => _LiveCommentsSectionState();
}

class _LiveCommentsSectionState extends State<LiveCommentsSection> {
  @override
  void initState() {
    super.initState();
    widget.service.ensureLoaded(widget.target);
  }

  @override
  void didUpdateWidget(covariant LiveCommentsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target ||
        !identical(oldWidget.service, widget.service)) {
      widget.service.ensureLoaded(widget.target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final thread = widget.service.thread(widget.target);
        final loading =
            thread.status == CommentLoad.idle ||
            thread.status == CommentLoad.loading;
        final count = thread.comments.length;
        final primaryCount = thread.comments
            .where((comment) => !comment.isDeleted && !comment.isReply)
            .map((comment) => comment.id)
            .toSet()
            .length;
        final countLabel = '$primaryCount${thread.hasMore ? '+' : ''}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showTitle)
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: style.foreground,
                          fontSize: widget.titleSize,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (widget.countBesideTitle &&
                          thread.status == CommentLoad.ready)
                        CommentCountBadge(label: countLabel, style: style),
                    ],
                  ),
                if ((!widget.countBesideTitle || !widget.showTitle) &&
                    thread.status == CommentLoad.ready &&
                    primaryCount > 0)
                  Padding(
                    padding: EdgeInsets.only(top: widget.showTitle ? 2 : 0),
                    child: Text(
                      '$countLabel сэтгэгдэл',
                      style: TextStyle(
                        color: style.foreground.withValues(alpha: .46),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (loading && count == 0)
              _Status(
                style: style,
                child: Semantics(
                  liveRegion: true,
                  label: 'Сэтгэгдэл ачаалж байна',
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (thread.status == CommentLoad.failed && count == 0)
              _Status(
                style: style,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      thread.error?.message ?? 'Сэтгэгдэл ачаалж чадсангүй.',
                      key: const ValueKey('live-comments-error'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: style.foreground.withValues(alpha: .8),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      key: const ValueKey('live-comments-retry'),
                      onPressed: () =>
                          unawaited(widget.service.load(widget.target)),
                      child: const Text('Дахин оролдох'),
                    ),
                  ],
                ),
              )
            else if (count == 0)
              widget.emptyState ?? _LiveEmpty(style: style)
            else ...[
              for (final comment in thread.comments)
                LiveCommentCard(
                  key: ValueKey('live-comment-${comment.id}'),
                  service: widget.service,
                  target: widget.target,
                  comment: comment,
                  style: style,
                  onReply: widget.onReply,
                  onEdit: widget.onEdit,
                  now: widget.now,
                ),
              _MoreFooter(
                style: style,
                loading: thread.loadingMore,
                error: thread.moreError,
                visible: thread.hasMore || thread.moreError != null,
                buttonKey: const ValueKey('live-more-comments'),
                label: 'Дараагийн сэтгэгдлүүдийг харах',
                onPressed: () =>
                    unawaited(widget.service.loadMore(widget.target)),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Shared count appearance for server-backed and local detail comments.
class CommentCountBadge extends StatelessWidget {
  const CommentCountBadge({
    super.key,
    required this.label,
    required this.style,
  });
  final String label;
  final CommentSheetStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label сэтгэгдэл',
    child: Container(
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: style.foreground.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: style.foreground,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status({required this.style, required this.child});
  final CommentSheetStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: style.surface.withValues(alpha: .62),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: style.foreground.withValues(alpha: .07)),
    ),
    child: child,
  );
}

class _LiveEmpty extends StatelessWidget {
  const _LiveEmpty({required this.style});
  final CommentSheetStyle style;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('live-comments-empty'),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
    decoration: BoxDecoration(
      color: style.surface.withValues(alpha: .62),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: style.foreground.withValues(alpha: .07)),
    ),
    child: Column(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: style.foreground.withValues(alpha: .08),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.forum_outlined,
            color: style.foreground.withValues(alpha: .62),
            size: 25,
          ),
        ),
        const SizedBox(height: 13),
        Text(
          'Одоогоор сэтгэгдэл байхгүй',
          style: TextStyle(
            color: style.foreground,
            fontSize: 15,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Анхны сэтгэгдлээ хуваалцаарай.',
          style: TextStyle(
            color: style.foreground.withValues(alpha: .5),
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class _MoreFooter extends StatelessWidget {
  const _MoreFooter({
    required this.style,
    required this.loading,
    required this.error,
    required this.visible,
    required this.buttonKey,
    required this.label,
    required this.onPressed,
  });

  final CommentSheetStyle style;
  final bool loading, visible;
  final ApiFailure? error;
  final Key buttonKey;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (!visible && !loading) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                error!.message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          if (loading)
            Semantics(
              liveRegion: true,
              label: 'Ачаалж байна',
              child: const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            TextButton(
              key: buttonKey,
              onPressed: onPressed,
              child: Text(error == null ? label : 'Дахин оролдох'),
            ),
        ],
      ),
    );
  }
}

/// One server comment with its hearts, replies and the owner's actions.
class LiveCommentCard extends StatefulWidget {
  const LiveCommentCard({
    super.key,
    required this.service,
    required this.target,
    required this.comment,
    required this.style,
    required this.onReply,
    required this.onEdit,
    this.now,
  });

  final CommentsService service;
  final CommentTarget target;
  final ApiComment comment;
  final CommentSheetStyle style;
  final ValueChanged<ApiComment> onReply, onEdit;
  final DateTime Function()? now;

  @override
  State<LiveCommentCard> createState() => _LiveCommentCardState();
}

class _LiveCommentCardState extends State<LiveCommentCard> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant LiveCommentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Answering this thread opens it, so the new reply is seen.
    if (widget.comment.replyCount > oldWidget.comment.replyCount) {
      final last = widget.service
          .repliesOf(widget.target, widget.comment.id)
          ?.items
          .lastOrNull;
      if (last != null && widget.service.owns(last)) _expanded = true;
    }
  }

  DateTime get _now => (widget.now ?? DateTime.now)();

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on ApiFailure catch (error) {
      if (mounted) _showFailure(context, error);
    } catch (error) {
      if (mounted) _showFailure(context, error);
    }
  }

  void _toggleReplies() {
    setState(() => _expanded = !_expanded);
  }

  Future<void> _delete(ApiComment comment) async {
    final confirmed = await askCommentDelete(
      context,
      isReply: comment.isReply,
      style: widget.style,
    );
    if (!confirmed || !mounted) return;
    await _guard(() => widget.service.delete(widget.target, comment));
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final comment = widget.comment;
    final service = widget.service;
    final state = service.repliesOf(widget.target, comment.id);
    final replyTotal = state == null
        ? comment.replyCount
        : comment.replyCount > state.items.length
        ? comment.replyCount
        : state.items.length;
    if (_expanded &&
        state != null &&
        !state.loading &&
        state.error == null &&
        !state.fetched &&
        service.hasUnloadedReplies(widget.target, comment.id)) {
      scheduleMicrotask(() {
        if (mounted) {
          unawaited(service.loadReplies(widget.target, comment.id));
        }
      });
    }
    return Material(
      color: Colors.transparent,
      child: Container(
        key: ValueKey('live-comment-body-${comment.id}'),
        padding: const EdgeInsets.fromLTRB(4, 15, 4, 15),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: style.foreground.withValues(alpha: .09)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CommentAvatar(author: comment.author, size: 36, style: style),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 7,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              comment.author.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: style.foreground,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              commentDateLabel(comment.createdAt, _now),
                              style: TextStyle(
                                color: style.foreground.withValues(alpha: .38),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!comment.isDeleted) _menu(comment),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _Content(comment: comment, style: style),
                  if (!comment.isDeleted) ...[
                    const SizedBox(height: 12),
                    _Metrics(
                      service: service,
                      comment: comment,
                      style: style,
                      onHeart: () => _guard(
                        () => service.toggleHeart(widget.target, comment.id),
                      ),
                      onReply: () => widget.onReply(comment),
                    ),
                  ],
                  if (replyTotal > 0) ...[
                    const SizedBox(height: 8),
                    _Disclosure(
                      key: ValueKey('live-replies-toggle-${comment.id}'),
                      count: replyTotal,
                      expanded: _expanded,
                      style: style,
                      onTap: _toggleReplies,
                    ),
                    if (_expanded && state != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final reply in state.items)
                              _LiveReplyRow(
                                key: ValueKey('live-reply-row-${reply.id}'),
                                service: service,
                                target: widget.target,
                                reply: reply,
                                rootAuthorId: comment.authorId,
                                style: style,
                                now: widget.now,
                                onReply: widget.onReply,
                                onEdit: widget.onEdit,
                                onDelete: _delete,
                                guard: _guard,
                              ),
                            _MoreFooter(
                              style: style,
                              loading: state.loading,
                              error: state.error,
                              visible:
                                  state.hasMore ||
                                  state.error != null ||
                                  service.hasUnloadedReplies(
                                    widget.target,
                                    comment.id,
                                  ),
                              buttonKey: ValueKey(
                                'live-more-replies-${comment.id}',
                              ),
                              label: 'Бусад хариултыг харах',
                              onPressed: () => unawaited(
                                service.loadReplies(
                                  widget.target,
                                  comment.id,
                                  more: state.hasMore,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu(ApiComment comment) {
    final own = widget.service.owns(comment);
    final busy = widget.service.isBusy(comment.id);
    return _ActionsMenu(
      key: ValueKey('live-comment-menu-${comment.id}'),
      style: widget.style,
      tooltip: 'Сэтгэгдлийн үйлдэл',
      text: comment.content,
      onReply: () => widget.onReply(comment),
      onEdit: own && !busy ? () => widget.onEdit(comment) : null,
      onDelete: own && !busy ? () => _delete(comment) : null,
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.comment, required this.style});
  final ApiComment comment;
  final CommentSheetStyle style;

  @override
  Widget build(BuildContext context) => comment.isDeleted
      ? Text(
          'Энэ сэтгэгдэл устгагдсан байна.',
          key: ValueKey('live-comment-deleted-${comment.id}'),
          style: TextStyle(
            color: style.foreground.withValues(alpha: .5),
            fontSize: 13,
            fontStyle: FontStyle.italic,
            height: 1.5,
          ),
        )
      : Text(
          comment.content,
          style: TextStyle(
            color: style.foreground.withValues(alpha: .84),
            fontSize: 13.5,
            height: 1.5,
          ),
        );
}

class _Metrics extends StatelessWidget {
  const _Metrics({
    required this.service,
    required this.comment,
    required this.style,
    required this.onHeart,
    required this.onReply,
    this.replyCount,
  });

  final CommentsService service;
  final ApiComment comment;
  final CommentSheetStyle style;
  final VoidCallback onHeart, onReply;
  final int? replyCount;

  @override
  Widget build(BuildContext context) {
    final busy = service.isHearting(comment.id);
    return Row(
      children: [
        _Metric(
          key: ValueKey('live-heart-${comment.id}'),
          asset: comment.hasHearted
              ? AppIconAssets.heartFilled
              : AppIconAssets.heartOutline,
          value: comment.reactionCount,
          style: style,
          active: comment.hasHearted,
          dimmed: busy,
          semanticLabel: comment.hasHearted ? 'Зүрх болих' : 'Зүрх дарах',
          toggled: comment.hasHearted,
          onTap: busy ? null : onHeart,
        ),
        const SizedBox(width: 16),
        _Metric(
          key: ValueKey('live-reply-${comment.id}'),
          asset: AppIconAssets.messageCircle,
          value: replyCount ?? comment.replyCount,
          style: style,
          semanticLabel: 'Хариулах',
          onTap: onReply,
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    super.key,
    required this.asset,
    required this.value,
    required this.style,
    required this.semanticLabel,
    required this.onTap,
    this.active = false,
    this.dimmed = false,
    this.toggled,
  });

  final String asset, semanticLabel;
  final int value;
  final CommentSheetStyle style;
  final bool active, dimmed;
  final bool? toggled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = (active
        ? style.foreground.withValues(alpha: .92)
        : style.foreground.withValues(alpha: .46));
    return Semantics(
      button: true,
      toggled: toggled,
      label: '$semanticLabel · $value',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Opacity(
          opacity: dimmed ? .5 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSvgIcon(asset, color: color, size: 16),
                const SizedBox(width: 5),
                Text(
                  '$value',
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Disclosure extends StatelessWidget {
  const _Disclosure({
    super.key,
    required this.count,
    required this.expanded,
    required this.style,
    required this.onTap,
  });

  final int count;
  final bool expanded;
  final CommentSheetStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = expanded ? 'Хариултуудыг хураах' : 'Хариултуудыг харах';
    return Semantics(
      button: true,
      expanded: expanded,
      label: '$label · $count',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$label · $count',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: style.foreground.withValues(alpha: .6),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: style.foreground.withValues(alpha: .5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  const _CommentAvatar({
    required this.author,
    required this.size,
    required this.style,
  });
  final CommentAuthor author;
  final double size;
  final CommentSheetStyle style;

  @override
  Widget build(BuildContext context) {
    final initial = author.name.trim().isEmpty
        ? 'У'
        : author.name.trim().characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: style.foreground.withValues(alpha: .1),
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: author.avatar == null
          ? Text(
              initial,
              style: TextStyle(
                color: style.foreground.withValues(alpha: .72),
                fontSize: size * .36,
                fontWeight: FontWeight.w900,
              ),
            )
          : UserAvatar(author.avatar!, size: size, fallbackLabel: author.name),
    );
  }
}

class _ActionsMenu extends StatelessWidget {
  const _ActionsMenu({
    super.key,
    required this.style,
    required this.tooltip,
    required this.text,
    required this.onReply,
    this.onEdit,
    this.onDelete,
  });

  final CommentSheetStyle style;
  final String tooltip, text;
  final VoidCallback onReply;
  final VoidCallback? onEdit, onDelete;

  PopupMenuItem<String> _item(
    String value,
    String label,
    IconData icon, {
    bool destructive = false,
  }) {
    final color = destructive
        ? style.surface.computeLuminance() > .5
              ? const Color(0xFFBE123C)
              : const Color(0xFFFF8FA3)
        : style.surfaceForeground;
    return PopupMenuItem<String>(
      value: value,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color.withValues(alpha: .85)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: PopupMenuButton<String>(
      tooltip: tooltip,
      color: style.surface,
      surfaceTintColor: Colors.transparent,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: style.surfaceForeground.withValues(alpha: .08)),
      ),
      onSelected: (action) async {
        switch (action) {
          case 'copy':
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('Сэтгэгдлийг хууллаа.')),
              );
            }
          case 'reply':
            onReply();
          case 'edit':
            onEdit?.call();
          case 'delete':
            onDelete?.call();
        }
      },
      itemBuilder: (_) => [
        if (onEdit != null) _item('edit', 'Засах', Icons.edit_outlined),
        if (onDelete != null)
          _item(
            'delete',
            'Устгах',
            Icons.delete_outline_rounded,
            destructive: true,
          ),
        _item('copy', 'Хуулах', Icons.content_copy_rounded),
        _item('reply', 'Хариулах', Icons.reply_rounded),
      ],
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 18,
        color: style.foreground.withValues(alpha: .48),
      ),
    ),
  );
}

class _LiveReplyRow extends StatelessWidget {
  const _LiveReplyRow({
    super.key,
    required this.service,
    required this.target,
    required this.reply,
    required this.rootAuthorId,
    required this.style,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.guard,
    this.now,
  });

  final CommentsService service;
  final CommentTarget target;
  final ApiComment reply;
  final String rootAuthorId;
  final CommentSheetStyle style;
  final ValueChanged<ApiComment> onReply, onEdit;
  final Future<void> Function(ApiComment) onDelete;
  final Future<void> Function(Future<void> Function()) guard;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final own = service.owns(reply);
    final busy = service.isBusy(reply.id);
    // Only name the person answered when it is not simply the thread's owner.
    final answered =
        reply.replyToUserId != null &&
            reply.replyToUserId != rootAuthorId &&
            reply.replyToName != null
        ? reply.replyToName
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CommentAvatar(author: reply.author, size: 32, style: style),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reply.author.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: style.foreground,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            commentDateLabel(
                              reply.createdAt,
                              (now ?? DateTime.now)(),
                            ),
                            style: TextStyle(
                              color: style.foreground.withValues(alpha: .45),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!reply.isDeleted)
                      _ActionsMenu(
                        key: ValueKey('live-comment-menu-${reply.id}'),
                        style: style,
                        tooltip: 'Хариултын үйлдэл',
                        text: reply.content,
                        onReply: () => onReply(reply),
                        onEdit: own && !busy ? () => onEdit(reply) : null,
                        onDelete: own && !busy ? () => onDelete(reply) : null,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (answered != null && !reply.isDeleted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '↪ $answered',
                      style: TextStyle(
                        color: style.foreground.withValues(alpha: .5),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                _Content(comment: reply, style: style),
                if (!reply.isDeleted)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _Metrics(
                      service: service,
                      comment: reply,
                      style: style,
                      replyCount: 0,
                      onHeart: () =>
                          guard(() => service.toggleHeart(target, reply.id)),
                      onReply: () => onReply(reply),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Writes to the server: a new comment, a reply, or an edit of the viewer's
/// own text. It wraps the shared composer so draft handling, header text and
/// close behavior are the same as for session comments.
class LiveCommentComposer extends StatelessWidget {
  const LiveCommentComposer({
    super.key,
    required this.service,
    required this.target,
    required this.style,
    required this.onSent,
    this.replyTo,
    this.editing,
    this.onClose,
    this.focusNode,
    this.autofocus = false,
  });

  final CommentsService service;
  final CommentTarget target;
  final CommentSheetStyle style;
  final VoidCallback onSent;
  final ApiComment? replyTo, editing;
  final VoidCallback? onClose;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final draftTarget = 'live:${target.key}';
    final answering = replyTo;
    final changing = editing;
    return ThreadCommentComposer(
      key: ValueKey(
        'live-compose:${target.key}:${answering?.id}:${changing?.id}',
      ),
      target: draftTarget,
      style: style,
      autofocus: autofocus,
      focusNode: focusNode,
      replyKey: answering == null ? null : 'live-reply:${answering.id}',
      replyAuthor: answering?.author.name,
      edit: changing == null
          ? null
          : CommentEdit(
              target: draftTarget,
              id: changing.id,
              text: changing.content,
            ),
      onClose: onClose,
      onSent: onSent,
      onSubmit: (text) async {
        if (changing != null) {
          await service.edit(target, changing, text);
        } else if (answering != null) {
          await service.reply(target, to: answering, content: text);
        } else {
          await service.post(target, text);
        }
      },
    );
  }
}
