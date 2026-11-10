import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../../domain/chat_message.dart';
import 'chat_bubble.dart';
import 'community_message.dart';

/// The conversation surface shared by private threads and community rooms:
/// the message list, the long-press action sheet and the composer. Both
/// screens render the same thing, so they render it from here.

/// The reaction palette. Six is enough to pick from without a keyboard.
const reactionPalette = <String>['👍', '❤️', '😂', '😮', '😢', '🔥'];

/// What the viewer picked from the long-press sheet.
sealed class MessageAction {
  const MessageAction();
}

class ReactWith extends MessageAction {
  const ReactWith(this.emoji);
  final String emoji;
}

class ReplyTo extends MessageAction {
  const ReplyTo();
}

class DeleteMessage extends MessageAction {
  const DeleteMessage();
}

/// Long-press menu for a message: react with an emoji, start a reply, or
/// delete the viewer's own message. A server-backed chat has no reactions, so
/// it turns the palette off with [reactions].
Future<MessageAction?> messageActions(
  BuildContext context, {
  bool reactions = true,
  bool canDelete = false,
}) => appSheet<MessageAction>(
  context,
  // The floating tab bar is drawn over a sheet opened inside a tab, so the
  // last row would sit underneath it.
  Padding(
    padding: EdgeInsets.only(bottom: sheetBarClearance(context)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reactions) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final emoji in reactionPalette)
                IconButton(
                  onPressed: () => Navigator.of(context).pop(ReactWith(emoji)),
                  tooltip: emoji,
                  icon: Text(emoji, style: const TextStyle(fontSize: 26)),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.reply_outlined, color: AppColors.gold),
          title: const Text('Хариулах'),
          onTap: () => Navigator.of(context).pop(const ReplyTo()),
        ),
        if (canDelete)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline, color: AppColors.gold),
            title: const Text('Устгах'),
            onTap: () => Navigator.of(context).pop(const DeleteMessage()),
          ),
      ],
    ),
  ),
);

/// One line of the history: a message, or the day it starts.
class _Row {
  const _Row.day(DateTime this.day) : message = null, continuation = false;
  const _Row.message(ChatMessage this.message, {this.continuation = false})
    : day = null;

  final DateTime? day;
  final ChatMessage? message;
  final bool continuation;
}

/// Same sender, same day, close together: shown under one header.
const _runGap = Duration(minutes: 5);

List<_Row> _rowsWithDays(List<ChatMessage> messages) {
  final rows = <_Row>[];
  ChatMessage? previous;
  for (final message in messages) {
    final at = message.sentAt.toLocal();
    final before = previous?.sentAt.toLocal();
    final newDay =
        before == null ||
        before.year != at.year ||
        before.month != at.month ||
        before.day != at.day;
    if (newDay) rows.add(_Row.day(at));
    rows.add(
      _Row.message(
        message,
        continuation:
            !newDay &&
            previous!.senderId == message.senderId &&
            message.replyToId == null &&
            at.difference(before) < _runGap,
      ),
    );
    previous = message;
  }
  return rows;
}

/// Scrolling message history, with the typing indicator as a trailing item.
///
/// [flat] is the community-room look: avatar-and-name rows grouped by day and
/// sender. Without it, messages are the private-thread bubbles.
class MessageList extends StatelessWidget {
  const MessageList({
    super.key,
    required this.scrollController,
    required this.messages,
    required this.currentUserId,
    required this.nameOf,
    required this.typingName,
    this.flat = false,
    this.avatarOf,
    this.onSenderTap,
    this.onLongPress,
    this.onReactionTap,
    this.header,
  });

  final ScrollController scrollController;
  final List<ChatMessage> messages;
  final String currentUserId;

  /// Resolves a sender id to a display name.
  final String? Function(String senderId) nameOf;

  /// Name of whoever is typing, or null.
  final String? typingName;

  final bool flat;

  /// Resolves a sender id to an avatar path. Only [flat] rows show avatars.
  final String? Function(String senderId)? avatarOf;
  final void Function(String senderId)? onSenderTap;

  final void Function(ChatMessage message)? onLongPress;
  final void Function(ChatMessage message, String emoji)? onReactionTap;

  /// Shown above the oldest message, such as the control that loads earlier
  /// ones.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    // The list is a plain builder, so a reply needs an id lookup to find the
    // message it quotes.
    final byId = {for (final message in messages) message.id: message};
    final rows = flat
        ? _rowsWithDays(messages)
        : [for (final message in messages) _Row.message(message)];

    final lead = header == null ? 0 : 1;
    return ListView.builder(
      controller: scrollController,
      padding: flat
          ? const EdgeInsets.only(top: 4, bottom: 12)
          : const EdgeInsets.all(16),
      itemCount: lead + rows.length + (typingName == null ? 0 : 1),
      itemBuilder: (context, position) {
        if (position < lead) return header!;
        final index = position - lead;
        if (typingName != null && index == rows.length) {
          return _TypingIndicator(name: typingName!, flat: flat);
        }
        final row = rows[index];
        if (row.day != null) {
          return DayDivider(dayLabel(row.day!, DateTime.now()));
        }
        final message = row.message!;
        final quoted = message.replyToId == null
            ? null
            : byId[message.replyToId];
        // A quote the server supplied stands in for a message not loaded.
        final replySender = quoted != null
            ? nameOf(quoted.senderId)
            : message.replyPreview?.senderName;
        final replyText = quoted?.text ?? message.replyPreview?.text;
        final longPress = onLongPress == null
            ? null
            : () => onLongPress!(message);
        final reactionTap = onReactionTap == null
            ? null
            : (String emoji) => onReactionTap!(message, emoji);
        if (flat) {
          return CommunityMessage(
            message: message,
            senderName: nameOf(message.senderId) ?? '',
            avatarPath: avatarOf?.call(message.senderId),
            isMine: message.senderId == currentUserId,
            isContinuation: row.continuation,
            currentUserId: currentUserId,
            replyToSender: replySender,
            replyToText: replyText,
            onSenderTap: onSenderTap == null
                ? null
                : () => onSenderTap!(message.senderId),
            onLongPress: longPress,
            onReactionTap: reactionTap,
          );
        }
        return ChatBubble(
          message: message,
          isMine: message.senderId == currentUserId,
          senderName: nameOf(message.senderId),
          replyToSender: replySender,
          replyToText: replyText,
          currentUserId: currentUserId,
          onLongPress: longPress,
          onReactionTap: reactionTap,
        );
      },
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator({required this.name, required this.flat});

  final String name;
  final bool flat;

  @override
  Widget build(BuildContext context) => flat
      ? Padding(
          // Lines up with the message text, past the avatar column.
          padding: const EdgeInsets.fromLTRB(68, 10, 16, 2),
          child: Text(
            '$name бичиж байна…',
            style: TextStyle(
              color: AppColors.text.withValues(alpha: .6),
              fontSize: 12,
            ),
          ),
        )
      : Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '$name бичиж байна…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        );
}

/// The input bar, with a reply preview strip above it when one is pending.
class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.controller,
    required this.onSend,
    this.sending = false,
    this.replyToName,
    this.replyToText,
    this.onCancelReply,
  });

  final TextEditingController controller;
  final VoidCallback onSend;

  /// A message is on its way: the field keeps its focus but cannot change, and
  /// sending waits, so one tap can never become two messages.
  final bool sending;

  /// Author and body of the message being answered, when replying.
  final String? replyToName;
  final String? replyToText;
  final VoidCallback? onCancelReply;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: shellBarClearance(context)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (replyToText != null)
          _ReplyStrip(
            name: replyToName,
            text: replyToText!,
            onCancel: onCancelReply,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  readOnly: sending,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: 'Мессеж бичих…',
                    hintStyle: TextStyle(
                      color: AppColors.text.withValues(alpha: .6),
                    ),
                    fillColor: AppColors.raised,
                    border: _fieldBorder(Colors.transparent),
                    enabledBorder: _fieldBorder(Colors.transparent),
                    focusedBorder: _fieldBorder(
                      AppColors.gold.withValues(alpha: .7),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                icon: const Icon(Icons.send_outlined),
                onPressed: sending ? null : onSend,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
  borderRadius: const BorderRadius.all(Radius.circular(24)),
  borderSide: BorderSide(color: color),
);

class _ReplyStrip extends StatelessWidget {
  const _ReplyStrip({
    required this.name,
    required this.text,
    required this.onCancel,
  });

  final String? name;
  final String text;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
    padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: const Border(left: BorderSide(color: AppColors.gold, width: 3)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name == null ? 'Хариулж байна' : '$name-д хариулж байна',
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onCancel,
          tooltip: 'Болих',
          iconSize: 18,
          color: AppColors.muted,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );
}
