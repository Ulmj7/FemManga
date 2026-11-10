import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/catalog.dart';
import '../../../../core/entitlements.dart';
import '../../../../core/network/api_failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../chat_routes.dart';
import '../domain/chat_community.dart';
import '../domain/live_chat.dart';
import 'widgets/chat_failure_view.dart';
import 'widgets/community_look.dart';
import 'widgets/community_tile.dart';
import 'widgets/conversation_body.dart';

/// A manhwa's community room.
///
/// Premium rooms are readable but not postable without a subscription: the
/// history stays visible behind a lock panel, so the value of joining is
/// obvious rather than hidden behind an empty wall.
///
/// A server decides access itself ([LiveChat]): a room it opens is one the
/// viewer may use, and one it refuses is explained by its own answer.
class CommunityRoomPage extends ConsumerWidget {
  const CommunityRoomPage({
    super.key,
    required this.communityId,
    this.tabPath = ChatRoutes.chat,
  });

  final String communityId;
  final String tabPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(chatRepositoryProvider);
    final live = ref.watch(liveChatProvider);
    if (live == null) {
      return _room(context, ref, repository.findCommunity(communityId), null);
    }
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        live.ensureRoom(communityId);
        final community = repository.findCommunity(communityId);
        if (community != null) return _room(context, ref, community, live);
        // Opened by a link, before the room list: wait for the room itself.
        final history = live.history(communityId);
        return Scaffold(
          appBar: AppBar(),
          body: history.status == ChatLoad.failed
              ? ChatFailureView(
                  history.error ?? const ApiFailure('Чат ачаалж чадсангүй.'),
                  onRetry: () => live.loadRoom(communityId),
                )
              : const ChatLoadingView(),
        );
      },
    );
  }

  Widget _room(
    BuildContext context,
    WidgetRef ref,
    ChatCommunity? community,
    LiveChat? live,
  ) {
    if (community == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'Коммунити олдсонгүй',
          'Буруу холбоосоор орсон байж магадгүй.',
          icon: Icons.groups_outlined,
        ),
      );
    }

    final look = communityLook(
      community,
      ref.watch(catalogProvider).find(community.mangaId),
      live: live != null,
    );
    final members = community.memberCount;
    final isSubscriber = ref.watch(entitlementsProvider).isSubscriber;
    final isLocked = community.isPremium && !isSubscriber;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CommunityAvatar(look.cover, size: 38, isLocked: isLocked),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    look.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (members != null)
                    Text(
                      '${formatMemberCount(members)} гишүүн',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ),
            // Unlocked rooms are marked by the gold ring already; the lock
            // only appears when it explains why the room is read-only.
            if (isLocked)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: AppColors.gold,
                ),
              ),
          ],
        ),
        // A locked room is only a preview, so the room tools stay out of it.
        actions: [
          // New messages from other people arrive when the room is loaded
          // again; there is no realtime feed to push them.
          if (live != null)
            IconButton(
              tooltip: 'Шинэчлэх',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => _refresh(context, live),
            ),
          if (!isLocked)
            IconButton(
              tooltip: 'Цэс',
              icon: const Icon(Icons.more_horiz),
              onPressed: () => context.push(
                ChatRoutes.info(ChatRoutes.community(tabPath, community.id)),
              ),
            ),
        ],
      ),
      body: isLocked
          ? _LockedRoom(communityId: community.id)
          : ConversationBody(
              conversationId: community.id,
              flat: true,
              // A message the server did not attribute has no profile to open.
              onSenderTap: (id) {
                if (id.isNotEmpty) context.openChatUser(tabPath, id);
              },
            ),
    );
  }

  Future<void> _refresh(BuildContext context, LiveChat live) async {
    await live.loadRoom(communityId);
    // A failed refresh keeps the history on screen; say that it failed.
    final failure = live.history(communityId).error;
    if (failure != null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }
}

/// The history stays on screen, dimmed and read-only, under a lock panel.
class _LockedRoom extends StatelessWidget {
  const _LockedRoom({required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: Opacity(
            opacity: .35,
            child: ConversationBody(
              conversationId: communityId,
              canPost: false,
              flat: true,
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Padding(
          padding: EdgeInsets.only(bottom: shellBarClearance(context)),
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.fieldBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xA6000000),
                  blurRadius: 32,
                  offset: Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lock_outline, color: AppColors.gold, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Захиалагчдад нээлттэй',
                      style: TextStyle(
                        color: AppColors.heading,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Энэ коммунитид бичихийн тулд захиалга идэвхтэй байх '
                  'шаардлагатай. Яриаг уншиж болно.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                AppPrimaryButton(
                  label: 'Захиалга идэвхжүүлэх',
                  onPressed: () => accessSheet(context),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
