import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../chat_routes.dart';
import 'widgets/avatar_stack.dart';
import 'widgets/conversation_body.dart';

/// Group thread screen. Message history, replies, reactions and the composer
/// are shared with Series Chat through [ConversationBody].
class ChatThreadPage extends ConsumerWidget {
  const ChatThreadPage({
    super.key,
    required this.conversationId,
    this.tabPath = ChatRoutes.chat,
  });

  final String conversationId;
  final String tabPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(chatRepositoryProvider);
    final conversation = repository.findConversation(conversationId);
    if (conversation == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'Групп олдсонгүй',
          'Буруу холбоосоор орсон байж магадгүй.',
          icon: Icons.chat_bubble_outline,
        ),
      );
    }
    final members = <ChatUser?>[
      for (final id in conversation.memberIds) repository.findUser(id),
    ].nonNulls.toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: () => context.push(
            ChatRoutes.members(ChatRoutes.thread(tabPath, conversation.id)),
          ),
          child: Row(
            children: [
              AvatarStack(members),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${members.length} гишүүн',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: ConversationBody(conversationId: conversation.id),
    );
  }
}
