import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/catalog.dart';
import '../../core/comments/comment_models.dart';
import '../../core/comments/comment_sheet.dart';
import '../../core/comments/comments_service.dart';
import '../../core/comments/live_comments.dart';
import '../../core/theme/manga_detail_theme.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets.dart';

/// A reader-owned route. Its chapter never follows the canvas underneath it.
class ReaderCommentsPage extends StatefulWidget {
  const ReaderCommentsPage({
    super.key,
    required this.manga,
    required this.chapter,
    required this.currentUserId,
    this.service,
    this.author = 'Та',
    this.avatarPath,
    this.autofocus = false,
  });

  final MangaDetailData manga;
  final ChapterSummary chapter;
  final CommentsService? service;
  final String currentUserId, author;
  final String? avatarPath;
  final bool autofocus;

  @override
  State<ReaderCommentsPage> createState() => _ReaderCommentsPageState();
}

class _ReaderCommentsPageState extends State<ReaderCommentsPage> {
  static const palette = MangaDetailPalette.reader;
  static const style = CommentSheetStyle(
    background: AppColors.background,
    surface: AppColors.background,
    accent: AppColors.gold,
    foreground: AppColors.text,
  );
  final _focus = FocusNode();
  final _scroll = ScrollController();
  String? _replyKey;
  CommentEdit? _edit;
  ApiComment? _liveReply, _liveEdit;

  String get _target => 'chapter:${widget.chapter.id}';

  void _write({
    String? reply,
    CommentEdit? edit,
    ApiComment? liveReply,
    ApiComment? liveEdit,
  }) {
    setState(() {
      _replyKey = reply;
      _edit = edit;
      _liveReply = liveReply;
      _liveEdit = liveEdit;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _resetComposer() {
    _focus.unfocus();
    setState(() {
      _replyKey = null;
      _edit = null;
      _liveReply = null;
      _liveEdit = null;
    });
  }

  Widget _composer() => widget.service != null
      ? LiveCommentComposer(
          service: widget.service!,
          target: CommentTarget.episode(widget.chapter.id),
          style: style,
          focusNode: _focus,
          autofocus: widget.autofocus,
          replyTo: _liveReply,
          editing: _liveEdit,
          onClose: _resetComposer,
          onSent: _resetComposer,
        )
      : ThreadCommentComposer(
          key: ValueKey('$_target:$_replyKey:${_edit?.draftKey}'),
          target: _target,
          style: style,
          focusNode: _focus,
          autofocus: widget.autofocus,
          author: widget.author,
          authorId: widget.currentUserId,
          avatarPath: widget.avatarPath,
          replyKey: _replyKey,
          edit: _edit,
          onClose: _resetComposer,
          onSent: _resetComposer,
        );

  @override
  void dispose() {
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chapterTitle = widget.chapter.title?.trim();
    final number = widget.chapter.numberLabel;
    final subtitle =
        chapterTitle == null || chapterTitle.isEmpty || chapterTitle == number
        ? 'Бүлэг $number'
        : 'Бүлэг $number · $chapterTitle';
    return Theme(
      data: palette.theme(Theme.of(context)),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xFF020617),
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          key: const ValueKey('reader-comments-page'),
          backgroundColor: palette.background,
          resizeToAvoidBottomInset: true,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      constraints: const BoxConstraints(minHeight: 64),
                      padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0x14FFFFFF)),
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Уншлага руу буцах',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const AppSvgIcon(
                              AppIconAssets.arrowLeft,
                              color: Color(0xFFF8FAFC),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Сэтгэгдэл',
                                  style: TextStyle(
                                    color: Color(0xFFF8FAFC),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ListenableBuilder(
                              listenable: CommentSession.revision,
                              builder: (context, _) => ReaderChapterComments(
                                manga: widget.manga,
                                chapter: widget.chapter,
                                palette: palette,
                                service: widget.service,
                                currentUserId: widget.currentUserId,
                                showEntry: false,
                                showTitle: false,
                                onCompose: () => _write(),
                                onReply: (key) => _write(reply: key),
                                onEdit: (edit) => _write(edit: edit),
                                onLiveReply: (reply) =>
                                    _write(liveReply: reply),
                                onLiveEdit: (edit) => _write(liveEdit: edit),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      key: const ValueKey('reader-comment-composer-bar'),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      color: palette.background,
                      child: _composer(),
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
}

class ReaderChapterComments extends StatefulWidget {
  const ReaderChapterComments({
    super.key,
    required this.manga,
    required this.chapter,
    required this.palette,
    required this.showEntry,
    required this.onCompose,
    required this.onReply,
    required this.onEdit,
    required this.currentUserId,
    this.service,
    this.onLiveReply,
    this.onLiveEdit,
    this.showTitle = true,
  });

  final MangaDetailData manga;
  final ChapterSummary chapter;
  final MangaDetailPalette palette;
  final bool showEntry;
  final bool showTitle;
  final VoidCallback onCompose;
  final ValueChanged<String> onReply;
  final ValueChanged<CommentEdit> onEdit;
  final String currentUserId;

  /// When set, comments come from the server instead of this session.
  final CommentsService? service;
  final ValueChanged<ApiComment>? onLiveReply, onLiveEdit;

  @override
  State<ReaderChapterComments> createState() => _ReaderChapterCommentsState();
}

class _ReaderChapterCommentsState extends State<ReaderChapterComments> {
  String get target => 'chapter:${widget.chapter.id}';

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
    final style = CommentSheetStyle(
      background: widget.palette.background,
      surface: widget.palette.surface,
      accent: widget.palette.accent,
      foreground: widget.palette.foreground,
    );
    if (widget.service case final service?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiveCommentsSection(
            service: service,
            target: CommentTarget.episode(widget.chapter.id),
            style: style,
            titleSize: 16,
            showTitle: widget.showTitle,
            onReply: widget.onLiveReply ?? (_) {},
            onEdit: widget.onLiveEdit ?? (_) {},
          ),
          const SizedBox(height: 12),
          if (widget.showEntry)
            OutlinedButton(
              onPressed: widget.onCompose,
              style: OutlinedButton.styleFrom(
                backgroundColor: widget.palette.background,
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: Text('Сэтгэгдэл бичих…'),
              ),
            ),
        ],
      );
    }
    final label = '${widget.chapter.numberLabel}-р бүлэг';
    final seeded =
        widget.manga.comments
            .where((comment) => comment.chapterLabel == label)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final local = CommentSession.threads[target] ?? const <LocalComment>[];
    final total = seeded.length + local.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.showTitle) ...[
              Text(
                'Сэтгэгдэл',
                style: TextStyle(
                  color: widget.palette.foreground,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 7),
            ],
            Text(
              widget.showTitle ? '$total' : '$total сэтгэгдэл',
              style: TextStyle(
                color: widget.palette.foreground.withValues(alpha: .42),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Одоогоор сэтгэгдэл алга. Эхний сэтгэгдлийг бичээрэй.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: widget.palette.textOn(
                  widget.palette.background,
                  opacity: .6,
                ),
                fontSize: 13,
              ),
            ),
          ),
        ...[
          for (var index = local.length - 1; index >= 0; index--)
            CommentFeedCard(
              key: ValueKey(CommentSession.commentKey(target, local[index])),
              author: local[index].author ?? 'Та',
              avatarAsset: local[index].avatarPath,
              text: local[index].text,
              dateLabel: 'Дөнгөж сая',
              spoiler: local[index].spoiler,
              showMetrics: false,
              interactionKey: CommentSession.commentKey(target, local[index]),
              localComment: local[index],
              commentTarget: target,
              currentUserId: widget.currentUserId,
              onEdit: widget.onEdit,
              interactive: true,
              onReply: widget.onReply,
              style: style,
            ),
          for (final comment in seeded)
            CommentFeedCard(
              key: ValueKey(
                'reader-seed:${comment.author}:${comment.createdAt}',
              ),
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
              onReply: widget.onReply,
              onEdit: widget.onEdit,
              currentUserId: widget.currentUserId,
              interactive: true,
              style: style,
            ),
        ],
        const SizedBox(height: 12),
        if (widget.showEntry)
          OutlinedButton(
            onPressed: widget.onCompose,
            style: OutlinedButton.styleFrom(
              backgroundColor: widget.palette.background,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: const Align(
              alignment: Alignment.centerLeft,
              child: Text('Сэтгэгдэл бичих…'),
            ),
          ),
      ],
    );
  }
}
