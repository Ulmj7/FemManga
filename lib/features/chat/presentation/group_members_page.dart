import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets.dart';
import '../../profile/profile_navigation.dart';
import '../chat_navigation.dart';

/// Group member list. Every member links to their profile so users can
/// discover each other from any group.
class GroupMembersPage extends ConsumerWidget {
  const GroupMembersPage({
    super.key,
    required this.conversationId,
    this.tabPath = '/chat',
  });

  final String conversationId;
  final String tabPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(chatRepositoryProvider);
    final conversation = repository.findConversation(conversationId);
    final members = <ChatUser?>[
      for (final id in conversation?.memberIds ?? const <String>[])
        repository.findUser(id),
    ].nonNulls.toList();
    return Scaffold(
      appBar: AppBar(title: Text(conversation?.title ?? 'Гишүүд')),
      body: members.isEmpty
          ? const EmptyState(
              'Гишүүн алга',
              'Группийн мэдээлэл ачаалагдаагүй.',
              icon: Icons.group_outlined,
            )
          : ListenableBuilder(
              listenable: watchProfileChanges(ref),
              builder: (context, _) => ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: members.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final member = members[index];
                  final isMe = member.id == repository.currentUserId;
                  return Card(
                    child: ListTile(
                      leading: UserAvatar(
                        member.avatarPath,
                        isOnline: readShowsOnline(
                          ref,
                          member.id,
                          connected: member.isOnline,
                        ),
                        fallbackLabel: member.name,
                      ),
                      title: Text(isMe ? '${member.name} (та)' : member.name),
                      subtitle: member.bio == null ? null : Text(member.bio!),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.openChatUser(tabPath, member.id),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
