import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/catalog.dart';
import '../../../../core/entitlements.dart';
import '../../../../core/network/api_failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../chat_routes.dart';
import '../domain/live_chat.dart';
import 'widgets/chat_failure_view.dart';
import 'widgets/community_look.dart';
import 'widgets/community_tile.dart';

/// Community list. Entry point of the Chat tab.
///
/// Against a server ([LiveChat]) the rooms arrive asynchronously, so the page
/// also shows loading and failure states, and can be pulled down to refresh.
class ChatListPage extends ConsumerWidget {
  const ChatListPage({super.key, this.tabPath = ChatRoutes.chat});

  final String tabPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(chatRepositoryProvider);
    final live = ref.watch(liveChatProvider);
    final controller = ref.watch(chatControllerProvider);
    final catalog = ref.watch(catalogProvider);
    final subscribed = ref.watch(entitlementsProvider).isSubscriber;
    return Scaffold(
      appBar: AppBar(title: const Text('Чат')),
      body: ListenableBuilder(
        listenable: Listenable.merge([controller, ?live]),
        builder: (context, _) {
          if (live != null) {
            live.ensureRooms();
            switch (live.roomsStatus) {
              case ChatLoad.idle || ChatLoad.loading:
                return const ChatLoadingView();
              case ChatLoad.failed:
                return ChatFailureView(
                  live.roomsError ?? const ApiFailure('Чат ачаалж чадсангүй.'),
                  onRetry: live.loadRooms,
                );
              case ChatLoad.ready:
                break;
            }
          }
          final communities = repository.communities();
          if (communities.isEmpty) {
            return live == null
                ? const EmptyState(
                    'Чат хоосон байна',
                    'Mock өгөгдөл ачаалагдаагүй. Backend холбогдоогүй.',
                    icon: Icons.chat_bubble_outline,
                  )
                : Center(
                    child: EmptyState(
                      'Чат хоосон байна',
                      'Одоогоор нээлттэй коммунити алга.',
                      icon: Icons.chat_bubble_outline,
                      action: OutlinedButton.icon(
                        onPressed: live.loadRooms,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Шинэчлэх'),
                      ),
                    ),
                  );
          }
          final list = ListView.separated(
            // Pulling down must work even when the rooms fit on screen.
            physics: live == null
                ? null
                : const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 4, bottom: 90),
            itemCount: communities.length,
            // Starts under the name, so the avatars read as one column.
            separatorBuilder: (_, _) => const Divider(
              height: 1,
              indent: 16 + CommunityTile.avatarSize + 16,
              color: AppColors.fieldBorder,
            ),
            itemBuilder: (context, index) {
              final community = communities[index];
              final look = communityLook(
                community,
                catalog.find(community.mangaId),
                live: live != null,
              );
              return CommunityTile(
                title: look.title,
                cover: look.cover,
                isLocked: community.isPremium && !subscribed,
                unread: controller.unread(community.id),
                onTap: () => context.openCommunity(tabPath, community.id),
              );
            },
          );
          return live == null
              ? list
              : RefreshIndicator(
                  onRefresh: () async {
                    await live.loadRooms();
                    // A failed refresh keeps the list; say that it failed.
                    final failure = live.roomsError;
                    if (failure != null && context.mounted) {
                      ScaffoldMessenger.maybeOf(context)
                        ?..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(content: Text(failure.message)),
                        );
                    }
                  },
                  child: list,
                );
        },
      ),
    );
  }
}
