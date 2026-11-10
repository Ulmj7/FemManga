import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets.dart';
import '../catalog.dart';
import '../theme/manga_detail_theme.dart';
import '../theme/app_colors.dart';
import '../network/api_failure.dart';

class LocalComment {
  const LocalComment(
    this.text,
    this.spoiler, {
    this.author,
    this.avatarPath,
    this.id,
    this.authorId,
  });
  final String text;
  final bool spoiler;
  final String? author, avatarPath, id, authorId;
}

class LocalReply {
  const LocalReply(
    this.text, {
    this.author = 'Та',
    this.avatarPath,
    this.id,
    this.authorId,
  });
  final String text;
  final String author;
  final String? avatarPath, id, authorId;
}

class CommentSheetStyle {
  const CommentSheetStyle({
    required this.background,
    required this.surface,
    required this.accent,
    required this.foreground,
  });
  final Color background, surface, accent, foreground;
  Color get surfaceForeground =>
      MangaDetailPalette.inkOn(surface, preferred: foreground);

  // Keep the original constructor shape; reader hints need no extra argument.
  Color get hintForeground =>
      background == AppColors.background && surface == background
      ? AppColors.formSecondary
      : surfaceForeground.withValues(alpha: .45);
}

/// Session-only drafts and comments, explicitly never presented as server posts.
class CommentSession {
  static int _serial = 0;
  static final _legacyIds = Expando<String>();
  static String newId() => 'session-${++_serial}';
  static String idFor(Object item) {
    final supplied = switch (item) {
      LocalComment(:final id) => id,
      LocalReply(:final id) => id,
      _ => null,
    };
    return supplied ?? (_legacyIds[item] ??= newId());
  }

  static String commentKey(String target, LocalComment comment) =>
      '$target:local:${idFor(comment)}';
  static final threads = <String, List<LocalComment>>{};
  static final drafts = <String, String>{};
  static final heartedComments = <String>{};
  static final replies = <String, List<LocalReply>>{};
  static final replyDrafts = <String, String>{};
  static final revision = ValueNotifier<int>(0);
  static void changed() => revision.value++;

  static bool owns(String? authorId, String? currentUserId) =>
      authorId != null && currentUserId != null && authorId == currentUserId;

  static bool saveEdit(CommentEdit edit, String text, bool spoiler) {
    if (edit.replyKey case final key?) {
      final items = replies[key];
      final index = items?.indexWhere((item) => idFor(item) == edit.id) ?? -1;
      if (index < 0) return false;
      final old = items![index];
      items[index] = LocalReply(
        text,
        id: edit.id,
        authorId: old.authorId,
        author: old.author,
        avatarPath: old.avatarPath,
      );
    } else {
      final items = threads[edit.target];
      final index = items?.indexWhere((item) => idFor(item) == edit.id) ?? -1;
      if (index < 0) return false;
      final old = items![index];
      items[index] = LocalComment(
        text,
        spoiler,
        id: edit.id,
        authorId: old.authorId,
        author: old.author,
        avatarPath: old.avatarPath,
      );
    }
    changed();
    return true;
  }

  static void delete(CommentEdit edit) {
    if (edit.replyKey case final key?) {
      replies[key]?.removeWhere((item) => idFor(item) == edit.id);
    } else {
      threads[edit.target]?.removeWhere((item) => idFor(item) == edit.id);
      final key = '${edit.target}:local:${edit.id}';
      replies.remove(key);
      replyDrafts.remove(key);
      heartedComments.remove(key);
      editDrafts.removeWhere(
        (draftKey, _) => draftKey.startsWith('$key:edit:'),
      );
    }
    editDrafts.remove(edit.draftKey);
    changed();
  }

  static final editDrafts = <String, String>{};
}

/// An edit has its own draft; opening it never overwrites the normal/reply draft.
class CommentEdit {
  const CommentEdit({
    required this.target,
    required this.id,
    required this.text,
    this.spoiler = false,
    this.replyKey,
  });
  factory CommentEdit.comment(String target, LocalComment comment) =>
      CommentEdit(
        target: target,
        id: CommentSession.idFor(comment),
        text: comment.text,
        spoiler: comment.spoiler,
      );
  factory CommentEdit.reply(String key, LocalReply reply) => CommentEdit(
    target: key,
    replyKey: key,
    id: CommentSession.idFor(reply),
    text: reply.text,
  );
  final String target, id, text;
  final String? replyKey;
  final bool spoiler;
  String get draftKey => '${replyKey ?? target}:edit:$id';
  bool get exists => replyKey == null
      ? (CommentSession.threads[target]?.any(
              (item) => CommentSession.idFor(item) == id,
            ) ??
            false)
      : (CommentSession.replies[replyKey]?.any(
              (item) => CommentSession.idFor(item) == id,
            ) ??
            false);
}

Future<void> confirmCommentDelete(
  BuildContext context,
  CommentEdit edit, {
  CommentSheetStyle? style,
}) async {
  final confirmed = await askCommentDelete(
    context,
    isReply: edit.replyKey != null,
    style: style,
  );
  if (confirmed) CommentSession.delete(edit);
}

/// Asks whether to delete. Deleting itself is the caller's job, so session
/// comments and server comments share one dialog.
Future<bool> askCommentDelete(
  BuildContext context, {
  required bool isReply,
  CommentSheetStyle? style,
}) async {
  final colors = Theme.of(context).colorScheme;
  final palette =
      style ??
      CommentSheetStyle(
        background: colors.surface,
        surface: colors.surface,
        accent: colors.primary,
        foreground: colors.onSurface,
      );
  final onAccent = palette.accent.computeLuminance() > .179
      ? Colors.black
      : Colors.white;
  final confirmed = await showDialog<bool>(
    context: context,
    barrierColor: palette.background.withValues(alpha: .55),
    builder: (context) => AlertDialog(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 340),
      insetPadding: const EdgeInsets.all(24),
      scrollable: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.foreground.withValues(alpha: .08)),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      titleTextStyle: TextStyle(
        color: palette.foreground,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: palette.foreground.withValues(alpha: .8),
        fontSize: 14,
        height: 1.45,
      ),
      title: const Text('Сэтгэгдлийг устгах уу?'),
      content: Text(
        isReply
            ? 'Энэ хариултыг устгана.'
            : 'Энэ сэтгэгдэл болон түүний хариултуудыг устгана.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(
            foregroundColor: palette.foreground.withValues(alpha: .72),
            minimumSize: const Size(88, 44),
          ),
          child: const Text('Болих'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accent,
            foregroundColor: onAccent,
            minimumSize: const Size(88, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Устгах'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// A keyboard-adjacent composer that keeps the comment feed visible.
class ThreadCommentComposer extends StatefulWidget {
  const ThreadCommentComposer({
    super.key,
    required this.target,
    required this.style,
    required this.onSent,
    this.autofocus = false,
    this.replyKey,
    this.onClose,
    this.replyAuthor,
    this.focusNode,
    this.author = 'Та',
    this.avatarPath,
    this.authorId,
    this.edit,
    this.onSubmit,
  });
  final String target;
  final CommentSheetStyle style;
  final VoidCallback onSent;
  final bool autofocus;
  final String? replyKey;
  final VoidCallback? onClose;
  final String? replyAuthor;
  final FocusNode? focusNode;
  final String author;
  final String? avatarPath;
  final String? authorId;
  final CommentEdit? edit;

  /// Server-backed submit. Without it the text is kept in [CommentSession].
  /// Completing normally means the server accepted the text; throwing keeps the
  /// draft in the box and shows the failure beneath it.
  final Future<void> Function(String text)? onSubmit;

  @override
  State<ThreadCommentComposer> createState() => _ThreadCommentComposerState();
}

class _ThreadCommentComposerState extends State<ThreadCommentComposer> {
  late final controller = TextEditingController(
    text: widget.edit != null
        ? CommentSession.editDrafts[widget.edit!.draftKey] ?? widget.edit!.text
        : widget.replyKey == null
        ? CommentSession.drafts[widget.target]
        : CommentSession.replyDrafts[widget.replyKey],
  );
  late bool spoiler = widget.edit?.spoiler ?? false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
  }

  void _changed() {
    final drafts = widget.edit != null
        ? CommentSession.editDrafts
        : widget.replyKey == null
        ? CommentSession.drafts
        : CommentSession.replyDrafts;
    final target = widget.edit?.draftKey ?? widget.replyKey ?? widget.target;
    if (controller.text.isEmpty) {
      drafts.remove(target);
    } else {
      drafts[target] = controller.text;
    }
    if (mounted) setState(() {});
  }

  Future<void> _submit(String text) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    String? failure;
    try {
      await widget.onSubmit!(text);
    } on ApiFailure catch (error) {
      failure = error.message;
    } catch (_) {
      failure = 'Илгээж чадсангүй. Дахин оролдоно уу.';
    }
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _sending = false;
        _error = failure;
      });
      return;
    }
    // Accepted: clearing the box also drops the saved draft.
    controller.clear();
    setState(() => _sending = false);
    widget.onSent();
  }

  void _send() {
    final text = controller.text.trim();
    if (text.isEmpty || _sending) return;
    if (widget.onSubmit != null) {
      unawaited(_submit(text));
      return;
    }
    if (widget.edit case final edit?) {
      if (!CommentSession.saveEdit(edit, text, spoiler)) {
        widget.onClose?.call();
        return;
      }
      CommentSession.editDrafts.remove(edit.draftKey);
      widget.onSent();
      return;
    } else if (widget.replyKey case final replyKey?) {
      CommentSession.replies
          .putIfAbsent(replyKey, () => [])
          .add(
            LocalReply(
              text,
              author: widget.author,
              avatarPath: widget.avatarPath,
              id: CommentSession.newId(),
              authorId: widget.authorId,
            ),
          );
    } else {
      CommentSession.threads
          .putIfAbsent(widget.target, () => [])
          .add(
            LocalComment(
              text,
              spoiler,
              author: widget.author,
              avatarPath: widget.avatarPath,
              id: CommentSession.newId(),
              authorId: widget.authorId,
            ),
          );
    }
    controller.clear();
    spoiler = false;
    CommentSession.changed();
    widget.onSent();
  }

  @override
  void dispose() {
    controller
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: widget.style.surface.withValues(alpha: .92),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(28),
      side:
          widget.style.background == AppColors.background &&
              widget.style.surface == widget.style.background
          ? BorderSide(
              color: widget.style.surfaceForeground.withValues(alpha: .2),
            )
          : BorderSide.none,
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 5, 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.edit != null)
                  Text(
                    'Сэтгэгдэл засах',
                    style: TextStyle(
                      color: widget.style.surfaceForeground.withValues(
                        alpha: .65,
                      ),
                      fontSize: 11,
                    ),
                  ),
                if (widget.edit == null &&
                    widget.replyKey != null &&
                    widget.replyAuthor != null)
                  Text(
                    '${widget.replyAuthor}-д хариулах',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: widget.style.surfaceForeground.withValues(
                        alpha: .65,
                      ),
                      fontSize: 11,
                    ),
                  ),
                TextField(
                  focusNode: widget.focusNode,
                  controller: controller,
                  autofocus: widget.autofocus,
                  // Not `enabled`: losing focus would hide the keyboard, and
                  // the Reader closes its composer when that happens.
                  readOnly: _sending,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  style: TextStyle(
                    color: widget.style.surfaceForeground,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: widget.replyKey == null
                        ? 'Сэтгэгдэл бичих…'
                        : 'Хариулт бичих…',
                    hintStyle: TextStyle(color: widget.style.hintForeground),
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        key: const ValueKey('comment-composer-error'),
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: _sending
                ? 'Илгээж байна'
                : widget.edit == null
                ? 'Илгээх'
                : 'Хадгалах',
            onPressed: controller.text.trim().isEmpty || _sending
                ? null
                : _send,
            icon: _sending
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: widget.style.surfaceForeground,
                    ),
                  )
                : Icon(
                    Icons.arrow_upward_rounded,
                    size: 21,
                    color: widget.style.surfaceForeground.withValues(
                      alpha: controller.text.trim().isEmpty ? .25 : .9,
                    ),
                  ),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: 'Хаах',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    ),
  );
}

Future<void> comments(
  BuildContext context,
  String target, {
  String? title,
  CommentSheetStyle? style,
}) {
  if (style == null) {
    return appSheet<void>(context, CommentSheet(target: target, title: title));
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .62),
    builder: (sheetContext) {
      final media = MediaQuery.of(sheetContext);
      return AnimatedPadding(
        duration: motion(sheetContext, 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              height:
                  (media.size.height - media.viewInsets.bottom)
                      .clamp(320, 900)
                      .toDouble() *
                  .86,
              decoration: BoxDecoration(
                color: style.background,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border(
                  top: BorderSide(
                    color: style.foreground.withValues(alpha: .09),
                  ),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x77000000),
                    blurRadius: 30,
                    offset: Offset(0, -8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: CommentSheet(target: target, title: title, style: style),
            ),
          ),
        ),
      );
    },
  );
}

class CommentSheet extends StatefulWidget {
  const CommentSheet({
    super.key,
    required this.target,
    this.title,
    this.style,
    this.failSending = false,
  });
  final String target;
  final String? title;
  final CommentSheetStyle? style;
  final bool failSending;
  @override
  State<CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<CommentSheet> {
  late final controller = TextEditingController(
    text: CommentSession.drafts[widget.target],
  );
  final listController = ScrollController();
  bool spoiler = false, sending = false, failed = false;
  final revealed = <int>{};

  @override
  void initState() {
    super.initState();
    controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    CommentSession.drafts[widget.target] = controller.text;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (controller.text.trim().isEmpty) {
      CommentSession.drafts.remove(widget.target);
    } else {
      CommentSession.drafts[widget.target] = controller.text;
    }
    controller
      ..removeListener(_onTextChanged)
      ..dispose();
    listController.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (controller.text.trim().isEmpty || sending) return;
    setState(() {
      sending = true;
      failed = false;
    });
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    if (widget.failSending) {
      setState(() {
        sending = false;
        failed = true;
      });
      return;
    }
    CommentSession.threads
        .putIfAbsent(widget.target, () => [])
        .add(LocalComment(controller.text.trim(), spoiler));
    CommentSession.changed();
    setState(() {
      sending = false;
      spoiler = false;
    });
    controller.clear();
    CommentSession.drafts.remove(widget.target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !listController.hasClients) return;
      listController.animateTo(
        listController.position.maxScrollExtent,
        duration: motion(context, 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.style == null ? _legacy(context) : _themed(context, widget.style!);

  Widget _themed(BuildContext context, CommentSheetStyle style) {
    final entries = CommentSession.threads[widget.target] ?? [];
    final canSend = controller.text.trim().isNotEmpty && !sending;
    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 34,
          height: 4,
          decoration: BoxDecoration(
            color: style.foreground.withValues(alpha: .68),
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title ?? 'Сэтгэгдэл',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: style.foreground,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${entries.length} сэтгэгдэл',
                      style: TextStyle(
                        color: style.foreground.withValues(alpha: .52),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Хаах',
                onPressed: () => Navigator.pop(context),
                icon: Icon(
                  Icons.close_rounded,
                  color: style.foreground.withValues(alpha: .74),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 13,
                color: style.foreground.withValues(alpha: .45),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Зөвхөн энэ session-д хадгална',
                  style: TextStyle(
                    color: style.foreground.withValues(alpha: .46),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? _CommentEmptyState(style: style)
              : ListView.separated(
                  controller: listController,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox.shrink(),
                  itemBuilder: (context, index) => CommentFeedCard(
                    author: 'Та',
                    text: entries[index].text,
                    dateLabel: 'Дөнгөж сая',
                    spoiler: entries[index].spoiler,
                    showMetrics: false,
                    style: style,
                  ),
                ),
        ),
        _CommentComposer(
          controller: controller,
          style: style,
          spoiler: spoiler,
          sending: sending,
          failed: failed,
          canSend: canSend,
          onSpoilerChanged: (value) => setState(() => spoiler = value),
          onSend: send,
        ),
      ],
    );
  }

  Widget _legacy(BuildContext context) {
    final entries = CommentSession.threads[widget.target] ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.title ?? 'Сэтгэгдэл',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Туршилтын горим · зөвхөн энэ session-д хадгална. Серверт нийтлэхгүй.',
        ),
        if (entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Одоогоор сэтгэгдэл байхгүй.'),
          ),
        for (var i = 0; i < entries.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text(
              entries[i].spoiler && !revealed.contains(i)
                  ? 'Спойлер · дарж харах'
                  : entries[i].text,
            ),
            onTap: () => setState(() => revealed.add(i)),
          ),
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'Сэтгэгдлээ бичих',
            border: OutlineInputBorder(),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Спойлер агуулсан'),
          value: spoiler,
          onChanged: sending
              ? null
              : (value) => setState(() => spoiler = value!),
        ),
        if (failed) const Text('Илгээж чадсангүй. Бичсэн текст хадгалагдсан.'),
        FilledButton(
          onPressed: sending ? null : send,
          child: Text(
            sending
                ? 'Хадгалж байна…'
                : failed
                ? 'Дахин оролдох'
                : 'Session-д нэмэх',
          ),
        ),
      ],
    );
  }
}

class _CommentComposer extends StatelessWidget {
  const _CommentComposer({
    required this.controller,
    required this.style,
    required this.spoiler,
    required this.sending,
    required this.failed,
    required this.canSend,
    required this.onSpoilerChanged,
    required this.onSend,
  });
  final TextEditingController controller;
  final CommentSheetStyle style;
  final bool spoiler, sending, failed, canSend;
  final ValueChanged<bool> onSpoilerChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      14,
      8,
      14,
      MediaQuery.paddingOf(context).bottom + 10,
    ),
    decoration: BoxDecoration(
      color: style.background,
      border: Border(
        top: BorderSide(color: style.foreground.withValues(alpha: .08)),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 3, 5, 3),
          decoration: BoxDecoration(
            color: style.surface.withValues(alpha: .82),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: failed
                  ? Colors.redAccent.withValues(alpha: .58)
                  : style.foreground.withValues(alpha: .09),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(right: 9),
                decoration: BoxDecoration(
                  color: style.foreground.withValues(alpha: .09),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  'Т',
                  style: TextStyle(
                    color: style.foreground.withValues(alpha: .68),
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: !sending,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  style: TextStyle(color: style.foreground, height: 1.35),
                  decoration: InputDecoration(
                    filled: false,
                    hintText: 'Сэтгэгдлээ бичих…',
                    hintStyle: TextStyle(
                      color: style.foreground.withValues(alpha: .4),
                    ),
                    counterText: controller.text.length >= 900
                        ? '${controller.text.length}/1000'
                        : '',
                    counterStyle: TextStyle(
                      color: style.foreground.withValues(alpha: .42),
                      fontSize: 10,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              Tooltip(
                message: spoiler ? 'Спойлерыг цуцлах' : 'Спойлер болгох',
                child: InkWell(
                  onTap: sending ? null : () => onSpoilerChanged(!spoiler),
                  borderRadius: BorderRadius.circular(99),
                  child: AnimatedContainer(
                    duration: motion(context, 140),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: spoiler
                          ? style.foreground.withValues(alpha: .12)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      spoiler
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_outlined,
                      size: 16,
                      color: style.foreground.withValues(
                        alpha: spoiler ? .82 : .45,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 3),
              IconButton.filled(
                tooltip: failed ? 'Дахин оролдох' : 'Илгээх',
                onPressed: canSend ? onSend : null,
                style: IconButton.styleFrom(
                  backgroundColor: style.foreground.withValues(alpha: .9),
                  foregroundColor: style.background,
                  disabledBackgroundColor: style.foreground.withValues(
                    alpha: .08,
                  ),
                  disabledForegroundColor: style.foreground.withValues(
                    alpha: .3,
                  ),
                  minimumSize: const Size(38, 38),
                  maximumSize: const Size(38, 38),
                ),
                icon: sending
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: style.background,
                        ),
                      )
                    : failed
                    ? const Icon(Icons.refresh_rounded, size: 19)
                    : AppSvgIcon(
                        AppIconAssets.messageCircle,
                        color: style.background,
                        size: 19,
                      ),
              ),
            ],
          ),
        ),
        if (failed) ...[
          const SizedBox(height: 7),
          const Text(
            'Илгээж чадсангүй. Бичсэн текст хадгалагдсан.',
            style: TextStyle(color: Colors.redAccent, fontSize: 11),
          ),
        ],
      ],
    ),
  );
}

class _CommentEmptyState extends StatelessWidget {
  const _CommentEmptyState({required this.style});
  final CommentSheetStyle style;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: style.foreground.withValues(alpha: .08),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.forum_outlined,
            color: style.foreground.withValues(alpha: .62),
            size: 27,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Одоогоор сэтгэгдэл байхгүй',
          style: TextStyle(
            color: style.foreground,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Анхны сэтгэгдлээ бичээрэй.',
          style: TextStyle(
            color: style.foreground.withValues(alpha: .5),
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class CommentFeedCard extends StatefulWidget {
  const CommentFeedCard({
    super.key,
    required this.author,
    required this.text,
    required this.style,
    this.dateLabel,
    this.chapterLabel,
    this.likes = 0,
    this.dislikes = 0,
    this.replies = 0,
    this.spoiler = false,
    this.showMetrics = true,
    this.avatarAsset,
    this.interactionKey,
    this.interactive = false,
    this.onReply,
    this.replyItems = const [],
    this.localComment,
    this.commentTarget,
    this.currentUserId,
    this.onEdit,
  });

  final String author;
  final String text;
  final CommentSheetStyle style;
  final String? dateLabel;
  final String? chapterLabel;
  final String? avatarAsset;
  final String? interactionKey;
  final int likes, dislikes, replies;
  final bool spoiler, showMetrics, interactive;
  final ValueChanged<String>? onReply;
  final List<MangaReplySummary> replyItems;
  final LocalComment? localComment;
  final String? commentTarget, currentUserId;
  final ValueChanged<CommentEdit>? onEdit;

  @override
  State<CommentFeedCard> createState() => _CommentFeedCardState();
}

class _CommentFeedCardState extends State<CommentFeedCard> {
  bool revealed = false;
  bool replying = false;
  bool expandedReplies = false;
  int _replyCount = 0;
  late final TextEditingController replyController;

  String? get interactionKey => widget.interactionKey;
  bool get hearted =>
      interactionKey != null &&
      CommentSession.heartedComments.contains(interactionKey);
  List<LocalReply> get localReplies => interactionKey == null
      ? const []
      : CommentSession.replies[interactionKey] ?? const [];
  List<MangaReplySummary> get allReplies => [
    ...widget.replyItems,
    for (final reply in localReplies)
      MangaReplySummary(
        id: CommentSession.idFor(reply),
        author: reply.author,
        avatarAsset: reply.avatarPath,
        text: reply.text,
      ),
  ];

  @override
  void initState() {
    super.initState();
    CommentSession.revision.addListener(_refreshThread);
    _replyCount = localReplies.length;
    replyController = TextEditingController(
      text: interactionKey == null
          ? null
          : CommentSession.replyDrafts[interactionKey],
    )..addListener(_saveReplyDraft);
  }

  void _refreshThread() {
    if (mounted) {
      setState(() {
        if (localReplies.length > _replyCount) expandedReplies = true;
        _replyCount = localReplies.length;
      });
    }
  }

  Widget _buildReplyList(
    List<MangaReplySummary> replies,
    CommentSheetStyle style,
  ) => expandedReplies
      ? Padding(
          padding: const EdgeInsets.only(left: 8, top: 8),
          child: Column(
            children: [
              for (final reply in replies)
                _ReplyRow(
                  key: ValueKey(reply.id),
                  reply: reply,
                  style: style,
                  actions: _localReplyActions(reply.id),
                ),
            ],
          ),
        )
      : const SizedBox(width: double.infinity);

  void _requestReply() {
    final key = interactionKey;
    if (widget.onReply != null && key != null) {
      widget.onReply!(key);
    } else {
      setState(() => replying = !replying);
    }
  }

  void _saveReplyDraft() {
    final key = interactionKey;
    if (key == null) return;
    final value = replyController.text;
    if (value.isEmpty) {
      CommentSession.replyDrafts.remove(key);
    } else {
      CommentSession.replyDrafts[key] = value;
    }
    if (mounted) setState(() {});
  }

  void _toggleHeart() {
    final key = interactionKey;
    if (key == null) return;
    setState(() {
      if (!CommentSession.heartedComments.remove(key)) {
        CommentSession.heartedComments.add(key);
      }
    });
    CommentSession.changed();
  }

  void _sendReply() {
    final key = interactionKey;
    final text = replyController.text.trim();
    if (key == null || text.isEmpty) return;
    CommentSession.replies.putIfAbsent(key, () => []).add(LocalReply(text));
    CommentSession.replyDrafts.remove(key);
    replyController.clear();
    setState(() {
      replying = false;
      expandedReplies = true;
    });
    CommentSession.changed();
  }

  PopupMenuItem<String> _actionItem(
    String value,
    String label,
    IconData icon, {
    bool destructive = false,
  }) {
    final style = widget.style;
    final color = destructive
        ? style.surface.computeLuminance() > .5
              ? const Color(0xFFBE123C)
              : const Color(0xFFFF8FA3)
        : style.foreground;
    return PopupMenuItem<String>(
      value: value,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: color.withValues(alpha: destructive ? 1 : .78),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _localReplyActions(String id) {
    final key = interactionKey;
    if (key == null || widget.onEdit == null) return null;
    LocalReply? local;
    for (final reply in localReplies) {
      if (CommentSession.idFor(reply) == id) local = reply;
    }
    if (local == null ||
        !CommentSession.owns(local.authorId, widget.currentUserId)) {
      return null;
    }
    final edit = CommentEdit.reply(key, local);
    return SizedBox(
      width: 44,
      height: 44,
      child: PopupMenuButton<String>(
        tooltip: 'Хариултын үйлдэл',
        color: widget.style.surface,
        surfaceTintColor: Colors.transparent,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: widget.style.foreground.withValues(alpha: .08),
          ),
        ),
        onSelected: (action) {
          if (action == 'edit') widget.onEdit!(edit);
          if (action == 'delete') {
            confirmCommentDelete(context, edit, style: widget.style);
          }
        },
        itemBuilder: (_) => [
          _actionItem('edit', 'Засах', Icons.edit_outlined),
          _actionItem(
            'delete',
            'Устгах',
            Icons.delete_outline_rounded,
            destructive: true,
          ),
        ],
        icon: Icon(
          Icons.more_horiz_rounded,
          size: 18,
          color: widget.style.foreground.withValues(alpha: .48),
        ),
      ),
    );
  }

  Widget _actionsMenu(bool hidden) => SizedBox(
    width: 44,
    height: 44,
    child: PopupMenuButton<String>(
      tooltip: 'Сэтгэгдлийн үйлдэл',
      color: widget.style.surface,
      surfaceTintColor: Colors.transparent,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: widget.style.foreground.withValues(alpha: .08)),
      ),
      onSelected: (action) async {
        if (action == 'copy') {
          await Clipboard.setData(
            ClipboardData(text: hidden ? 'Спойлер сэтгэгдэл' : widget.text),
          );
          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Сэтгэгдлийг хууллаа.')));
        } else if (action == 'edit' &&
            widget.localComment != null &&
            widget.commentTarget != null) {
          widget.onEdit?.call(
            CommentEdit.comment(widget.commentTarget!, widget.localComment!),
          );
        } else if (action == 'delete' &&
            widget.localComment != null &&
            widget.commentTarget != null) {
          await confirmCommentDelete(
            context,
            CommentEdit.comment(widget.commentTarget!, widget.localComment!),
            style: widget.style,
          );
        } else if (action == 'reply') {
          _requestReply();
        } else if (action == 'spoiler') {
          setState(() => revealed = !revealed);
        }
      },
      itemBuilder: (_) => [
        if (widget.onEdit != null &&
            widget.commentTarget != null &&
            CommentSession.owns(
              widget.localComment?.authorId,
              widget.currentUserId,
            )) ...[
          _actionItem('edit', 'Засах', Icons.edit_outlined),
          _actionItem(
            'delete',
            'Устгах',
            Icons.delete_outline_rounded,
            destructive: true,
          ),
        ],
        _actionItem('copy', 'Хуулах', Icons.content_copy_rounded),
        if (widget.interactive)
          _actionItem('reply', 'Хариулах', Icons.reply_rounded),
        if (widget.spoiler)
          _actionItem(
            'spoiler',
            revealed ? 'Спойлер нуух' : 'Спойлер харах',
            revealed
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
      ],
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 18,
        color: widget.style.foreground.withValues(alpha: .48),
      ),
    ),
  );

  @override
  void dispose() {
    CommentSession.revision.removeListener(_refreshThread);
    replyController
      ..removeListener(_saveReplyDraft)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final hidden = widget.spoiler && !revealed;
    final initial = widget.author.trim().isEmpty
        ? 'У'
        : widget.author.trim().characters.first.toUpperCase();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: hidden ? () => setState(() => revealed = true) : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 15, 4, 15),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: style.foreground.withValues(alpha: .09),
              ),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: style.foreground.withValues(alpha: .1),
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: widget.avatarAsset == null
                    ? Text(
                        initial,
                        style: TextStyle(
                          color: style.foreground.withValues(alpha: .72),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      )
                    : UserAvatar(
                        widget.avatarAsset!,
                        size: 36,
                        fallbackLabel: widget.author,
                      ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      key: const ValueKey('comment-header'),
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 7,
                            runSpacing: 3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                widget.author,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: style.foreground,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (widget.chapterLabel case final chapter?)
                                Text(
                                  '· $chapter',
                                  style: TextStyle(
                                    color: style.foreground.withValues(
                                      alpha: .4,
                                    ),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (widget.dateLabel case final date?)
                                Text(
                                  date,
                                  style: TextStyle(
                                    color: style.foreground.withValues(
                                      alpha: .38,
                                    ),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (widget.showMetrics || widget.interactive)
                          _actionsMenu(hidden),
                      ],
                    ),
                    if (widget.spoiler) ...[
                      const SizedBox(height: 5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _CommentBadge(
                          label: 'Спойлер',
                          color: style.foreground.withValues(alpha: .09),
                          foreground: style.foreground.withValues(alpha: .68),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: motion(context, 180),
                      child: hidden
                          ? Container(
                              key: const ValueKey('hidden'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: style.foreground.withValues(alpha: .055),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: style.foreground.withValues(
                                    alpha: .08,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.visibility_off_rounded,
                                    size: 16,
                                    color: style.foreground.withValues(
                                      alpha: .58,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'Спойлер · дарж харах',
                                      style: TextStyle(
                                        color: style.foreground.withValues(
                                          alpha: .64,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Text(
                              widget.text,
                              key: const ValueKey('shown'),
                              style: TextStyle(
                                color: style.foreground.withValues(alpha: .84),
                                fontSize: 13.5,
                                height: 1.5,
                              ),
                            ),
                    ),
                    if (widget.showMetrics || widget.interactive) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _CommentSvgMetric(
                            asset: hearted
                                ? AppIconAssets.heartFilled
                                : AppIconAssets.heartOutline,
                            value: widget.likes + (hearted ? 1 : 0),
                            style: style,
                            active: hearted,
                            onTap: widget.interactive ? _toggleHeart : null,
                          ),
                          const SizedBox(width: 16),
                          _CommentSvgMetric(
                            asset: AppIconAssets.messageCircle,
                            value: allReplies.length,
                            style: style,
                            onTap: widget.interactive ? _requestReply : null,
                          ),
                        ],
                      ),
                    ],
                    if (allReplies.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _ReplyDisclosure(
                        replies: allReplies,
                        expanded: expandedReplies,
                        style: style,
                        onTap: () =>
                            setState(() => expandedReplies = !expandedReplies),
                      ),
                      if (motion(context, 160) == Duration.zero)
                        _buildReplyList(allReplies, style)
                      else
                        AnimatedSize(
                          duration: motion(context, 160),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _buildReplyList(allReplies, style),
                        ),
                    ],
                    if (replying) ...[
                      const SizedBox(height: 8),
                      _InlineReplyComposer(
                        controller: replyController,
                        style: style,
                        onSend: _sendReply,
                        author: widget.author,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentBadge extends StatelessWidget {
  const _CommentBadge({
    required this.label,
    required this.color,
    required this.foreground,
  });

  final String label;
  final Color color, foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: foreground,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _CommentSvgMetric extends StatelessWidget {
  const _CommentSvgMetric({
    required this.asset,
    required this.value,
    required this.style,
    this.active = false,
    this.onTap,
  });

  final String asset;
  final int value;
  final CommentSheetStyle style;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? style.foreground.withValues(alpha: .92)
        : style.foreground.withValues(alpha: .46);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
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
    );
  }
}

class _ReplyAvatar extends StatelessWidget {
  const _ReplyAvatar({
    required this.reply,
    required this.size,
    required this.style,
  });
  final MangaReplySummary reply;
  final double size;
  final CommentSheetStyle style;
  @override
  Widget build(BuildContext context) => reply.avatarAsset?.isNotEmpty == true
      ? UserAvatar(reply.avatarAsset!, size: size, fallbackLabel: reply.author)
      : CircleAvatar(
          radius: size / 2,
          backgroundColor: style.foreground.withValues(alpha: .08),
          child: Text(
            reply.author.characters.firstOrNull ?? '?',
            style: TextStyle(
              color: style.foreground.withValues(alpha: .75),
              fontSize: size * .4,
            ),
          ),
        );
}

class _ReplyDisclosure extends StatelessWidget {
  const _ReplyDisclosure({
    required this.replies,
    required this.expanded,
    required this.style,
    required this.onTap,
  });
  final List<MangaReplySummary> replies;
  final bool expanded;
  final CommentSheetStyle style;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final authors = <String>{};
    final preview = replies
        .where(
          (reply) => authors.add('${reply.author}:${reply.avatarAsset ?? ''}'),
        )
        .take(3)
        .toList();
    final label = expanded ? 'Хариултуудыг хураах' : 'Хариултуудыг харах';
    return Semantics(
      button: true,
      expanded: expanded,
      label: '$label · ${replies.length}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              if (!expanded) ...[
                SizedBox(
                  width: 24 + (preview.length - 1) * 17.0,
                  height: 24,
                  child: Stack(
                    children: [
                      for (final entry in preview.indexed)
                        Positioned(
                          left: entry.$1 * 17.0,
                          child: _ReplyAvatar(
                            reply: entry.$2,
                            size: 24,
                            style: style,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  '$label · ${replies.length}',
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

class _ReplyRow extends StatelessWidget {
  const _ReplyRow({
    super.key,
    required this.reply,
    required this.style,
    this.actions,
  });
  final MangaReplySummary reply;
  final CommentSheetStyle style;
  final Widget? actions;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ReplyAvatar(reply: reply, size: 32, style: style),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                key: const ValueKey('reply-header'),
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reply.author,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: style.foreground,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (reply.createdAt != null || reply.isDemo)
                          Text(
                            [
                              if (reply.createdAt case final date?)
                                '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}',
                              if (reply.isDemo) 'Жишээ',
                            ].join(' · '),
                            style: TextStyle(
                              color: style.foreground.withValues(alpha: .45),
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ?actions,
                ],
              ),
              const SizedBox(height: 4),
              Text(
                reply.text,
                style: TextStyle(
                  color: style.foreground.withValues(alpha: .82),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _InlineReplyComposer extends StatelessWidget {
  const _InlineReplyComposer({
    required this.controller,
    required this.style,
    required this.onSend,
    required this.author,
  });

  final TextEditingController controller;
  final CommentSheetStyle style;
  final VoidCallback onSend;
  final String author;

  @override
  Widget build(BuildContext context) {
    final canSend = controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 32, bottom: 7),
            child: Text(
              '$author-д хариулах',
              style: TextStyle(
                color: style.foreground.withValues(alpha: .42),
                fontSize: 11,
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: style.foreground.withValues(alpha: .09),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  'Т',
                  style: TextStyle(
                    color: style.foreground.withValues(alpha: .68),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: 500,
                  style: TextStyle(color: style.foreground, fontSize: 12),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    hintText: 'Хариу бичих…',
                    hintStyle: TextStyle(
                      color: style.foreground.withValues(alpha: .4),
                    ),
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Хариу илгээх',
                onPressed: canSend ? onSend : null,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  minimumSize: const Size(34, 34),
                  maximumSize: const Size(34, 34),
                ),
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                icon: Icon(
                  Icons.arrow_upward_rounded,
                  size: 20,
                  color: canSend
                      ? style.foreground
                      : style.foreground.withValues(alpha: .25),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
