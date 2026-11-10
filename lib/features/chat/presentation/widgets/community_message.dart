import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../../domain/chat_message.dart';
import 'attachment_thumb.dart';

/// Secondary text on the app's near-black. `AppColors.muted` is ~3.9:1 there,
/// too faint for 11-12px, so this lifts the body color instead.
final _quiet = AppColors.text.withValues(alpha: .6);

/// Names need to be told apart at a glance in a busy room. Soft tints, all
/// well above 4.5:1 on the background, and none of them gold: gold is "you".
const _nameColors = <Color>[
  Color(0xFFF0ABFC),
  Color(0xFFC4B5FD),
  Color(0xFF7DD3FC),
  Color(0xFF6EE7B7),
  Color(0xFFFDA4AF),
  Color(0xFFFDBA74),
];

/// A stable colour per sender, so someone keeps theirs across sessions.
Color senderColor(String senderId) {
  var hash = 0;
  for (final unit in senderId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _nameColors[hash % _nameColors.length];
}

/// `Өнөөдөр`, `Өчигдөр`, else `9-р сарын 18`.
String dayLabel(DateTime day, DateTime now) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(day.year, day.month, day.day)).inDays;
  if (days == 0) return 'Өнөөдөр';
  if (days == 1) return 'Өчигдөр';
  return '${day.month}-р сарын ${day.day}';
}

/// One message in a community room: a round avatar, then the name and time on
/// one line with the text under it. No bubble — a room reads as a feed.
///
/// A run of messages from the same sender collapses to a single header, so
/// [isContinuation] rows keep only the text, aligned under the first.
class CommunityMessage extends StatelessWidget {
  const CommunityMessage({
    super.key,
    required this.message,
    required this.senderName,
    required this.avatarPath,
    required this.isMine,
    required this.isContinuation,
    this.currentUserId,
    this.replyToSender,
    this.replyToText,
    this.onSenderTap,
    this.onLongPress,
    this.onReactionTap,
  });

  final ChatMessage message;
  final String senderName;
  final String? avatarPath;
  final bool isMine;
  final bool isContinuation;
  final String? currentUserId;
  final String? replyToSender, replyToText;
  final VoidCallback? onSenderTap, onLongPress;
  final ValueChanged<String>? onReactionTap;

  static const _avatar = 40.0;

  @override
  Widget build(BuildContext context) {
    final local = message.sentAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    final single = message.attachments.length == 1;

    return InkWell(
      onLongPress: onLongPress,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, isContinuation ? 1 : 12, 16, 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _avatar,
              child: isContinuation
                  ? null
                  : GestureDetector(
                      onTap: onSenderTap,
                      child: UserAvatar(
                        avatarPath ?? '',
                        size: _avatar,
                        fallbackLabel: senderName,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isContinuation)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            onTap: onSenderTap,
                            child: Text(
                              senderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isMine
                                    ? AppColors.gold
                                    : senderColor(message.senderId),
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          time,
                          style: TextStyle(color: _quiet, fontSize: 11),
                        ),
                        if (isMine) ...[
                          const SizedBox(width: 4),
                          Icon(
                            message.status == MessageStatus.read
                                ? Icons.done_all
                                : Icons.done,
                            size: 14,
                            color: _quiet,
                          ),
                        ],
                      ],
                    ),
                  if (replyToText != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          Icon(
                            Icons.subdirectory_arrow_right,
                            size: 14,
                            color: _quiet,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${replyToSender ?? 'Хариулт'}  ',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(text: replyToText),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: _quiet, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (message.text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        message.text,
                        style: const TextStyle(fontSize: 15, height: 1.4),
                      ),
                    ),
                  if (message.attachments.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final attachment in message.attachments)
                            AttachmentThumb(
                              attachment,
                              width: single ? 240 : 118,
                              height: single ? 170 : 118,
                            ),
                        ],
                      ),
                    ),
                  if (message.reactions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final entry in message.reactions.entries)
                            _Reaction(
                              emoji: entry.key,
                              count: entry.value.length,
                              mine: entry.value.contains(currentUserId),
                              onTap: onReactionTap == null
                                  ? null
                                  : () => onReactionTap!(entry.key),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Reaction extends StatelessWidget {
  const _Reaction({
    required this.emoji,
    required this.count,
    required this.mine,
    required this.onTap,
  });

  final String emoji;
  final int count;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: '$emoji $count',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: mine
              ? AppColors.gold.withValues(alpha: .16)
              : AppColors.raised,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: mine
                ? AppColors.gold.withValues(alpha: .6)
                : Colors.transparent,
          ),
        ),
        // `widthFactor` keeps the chip as wide as its text; a plain centred
        // Container would stretch across the whole row.
        child: Center(
          widthFactor: 1,
          child: Text(
            '$emoji $count',
            style: TextStyle(
              fontSize: 13,
              color: mine ? AppColors.goldLight : AppColors.text,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A hairline either side of the day's name, between messages of different days.
class DayDivider extends StatelessWidget {
  const DayDivider(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
    child: Row(
      children: [
        const Expanded(child: Divider(height: 1, color: AppColors.fieldBorder)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: TextStyle(
              color: _quiet,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Expanded(child: Divider(height: 1, color: AppColors.fieldBorder)),
      ],
    ),
  );
}
