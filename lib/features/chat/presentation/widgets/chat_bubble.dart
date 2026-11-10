import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/chat_message.dart';
import 'attachment_thumb.dart';

/// A single message bubble. Own messages align right in gold; group
/// messages align left with the sender name above the text.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.senderName,
    this.replyToSender,
    this.replyToText,
    this.currentUserId,
    this.onLongPress,
    this.onReactionTap,
  });

  final ChatMessage message;
  final bool isMine;
  final String? senderName;
  final String? replyToSender, replyToText, currentUserId;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onReactionTap;

  @override
  Widget build(BuildContext context) {
    final time =
        '${message.sentAt.hour.toString().padLeft(2, '0')}:'
        '${message.sentAt.minute.toString().padLeft(2, '0')}';
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.75,
          ),
          decoration: BoxDecoration(
            color: isMine ? AppColors.gold : AppColors.raised,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isMine && senderName != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    senderName!,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (replyToText != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${replyToSender ?? 'Хариулт'}: $replyToText',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: isMine ? Colors.black87 : null),
                  ),
                ),
              if (message.attachments.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: message.text.isEmpty ? 0 : 6,
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final attachment in message.attachments)
                        AttachmentThumb(
                          attachment,
                          width: message.attachments.length == 1 ? 220 : 108,
                          height: message.attachments.length == 1 ? 160 : 108,
                        ),
                    ],
                  ),
                ),
              if (message.text.isNotEmpty)
                Text(
                  message.text,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: isMine ? Colors.black : null),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: isMine ? Colors.black54 : Colors.grey,
                    ),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 4),
                    Icon(
                      message.status == MessageStatus.read
                          ? Icons.done_all
                          : Icons.done,
                      size: 14,
                      color: Colors.black54,
                    ),
                  ],
                ],
              ),
              if (message.reactions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    for (final entry in message.reactions.entries)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${entry.key} ${entry.value.length}'),
                        backgroundColor: entry.value.contains(currentUserId)
                            ? AppColors.gold.withValues(alpha: .35)
                            : null,
                        onPressed: onReactionTap == null
                            ? null
                            : () => onReactionTap!(entry.key),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
