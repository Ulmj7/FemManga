import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/catalog.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../chat_routes.dart';
import '../domain/live_chat.dart';
import 'widgets/community_look.dart';
import 'widgets/community_tile.dart';

/// Where the room's `⋯` leads: the manhwa's round cover in the top 30% of the
/// screen, then the room's tools as icon rows.
///
/// A server-backed room ([LiveChat]) offers only the tools its API can back:
/// it documents no member roster, shared media or push notifications, so those
/// rows are left out instead of shown empty.
class CommunityInfoPage extends ConsumerWidget {
  const CommunityInfoPage({
    super.key,
    required this.communityId,
    this.tabPath = ChatRoutes.chat,
  });

  final String communityId;
  final String tabPath;

  /// Share of the screen height the avatar block takes, status bar included.
  static const heroShare = .3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveChatProvider);
    return live == null
        ? _page(context, ref, null)
        : ListenableBuilder(
            listenable: live,
            builder: (context, _) => _page(context, ref, live),
          );
  }

  Widget _page(BuildContext context, WidgetRef ref, LiveChat? live) {
    final community = ref
        .watch(chatRepositoryProvider)
        .findCommunity(communityId);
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
    final controller = ref.watch(chatControllerProvider);
    final room = ChatRoutes.community(tabPath, community.id);

    final heroHeight = MediaQuery.sizeOf(context).height * heroShare;
    final topInset = MediaQuery.paddingOf(context).top;
    // What is left under the status bar has to hold avatar, name and count.
    final avatar = ((heroHeight - topInset) * .46).clamp(72.0, 112.0);
    final quiet = AppColors.text.withValues(alpha: .6);

    Widget row(IconData icon, String label, String location) => ListTile(
      onTap: () => context.push(location),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: AppColors.gold),
      title: Text(label),
      trailing: Icon(Icons.chevron_right, color: quiet),
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        // The hero starts behind the app bar, so the list must not add the
        // top inset itself.
        padding: EdgeInsets.only(bottom: shellBarClearance(context)),
        children: [
          SizedBox(
            key: const ValueKey('room-hero'),
            height: heroHeight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(24, topInset, 24, 0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // No ring here: the cover is the picture, not a badge.
                  CommunityAvatar(look.cover, size: avatar, framed: false),
                  const SizedBox(height: 14),
                  Text(
                    look.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (members != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${formatMemberCount(members)} гишүүн',
                      style: TextStyle(color: quiet, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (live == null) ...[
            row(Icons.groups_outlined, 'Гишүүд', ChatRoutes.members(room)),
            row(Icons.photo_library_outlined, 'Медиа', ChatRoutes.media(room)),
            row(Icons.badge_outlined, 'Хоч нэр', ChatRoutes.nicknames(room)),
          ],
          row(Icons.search, 'Хайх', ChatRoutes.search(room)),
          if (live == null)
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final on = controller.notifications(community.id);
                return SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  secondary: Icon(
                    on
                        ? Icons.notifications_outlined
                        : Icons.notifications_off_outlined,
                    color: AppColors.gold,
                  ),
                  title: const Text('Мэдэгдэл'),
                  subtitle: Text(
                    on
                        ? 'Шинэ мессеж утсанд мэдэгдэнэ'
                        : 'Энэ коммунитигаас мэдэгдэл ирэхгүй',
                    style: TextStyle(color: quiet, fontSize: 13),
                  ),
                  value: on,
                  onChanged: (value) =>
                      controller.setNotifications(community.id, value),
                );
              },
            ),
        ],
      ),
    );
  }
}
