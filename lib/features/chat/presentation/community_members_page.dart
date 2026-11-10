import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../../profile/profile_navigation.dart';
import '../chat_navigation.dart';
import '../chat_routes.dart';

/// Who is in the room, online first.
///
/// ponytail: communities are public and have no roster in the model yet, so
/// the mock roster is every known user. A backend would page real members.
List<ChatUser> communityRoster(ChatRepository repository) {
  final users = [...repository.users()];
  return [
    ...users.where((user) => user.isOnline),
    ...users.where((user) => !user.isOnline),
  ];
}

/// Round avatars with the nickname underneath, online members first; a tap
/// opens that member's profile.
class CommunityMembersPage extends ConsumerWidget {
  const CommunityMembersPage({
    super.key,
    required this.communityId,
    this.tabPath = ChatRoutes.chat,
  });

  final String communityId;
  final String tabPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = communityRoster(ref.watch(chatRepositoryProvider));
    final controller = ref.watch(chatControllerProvider);
    final profiles = watchProfileChanges(ref);
    // The status a member chose, not their connection: see ProfilePrivacy.
    bool shownOnline(ChatUser member) =>
        readShowsOnline(ref, member.id, connected: member.isOnline);

    List<Widget> section(String label, List<ChatUser> group) => [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Text(
            '$label · ${group.length}',
            style: TextStyle(
              color: AppColors.text.withValues(alpha: .6),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 120,
            mainAxisSpacing: 16,
            crossAxisSpacing: 8,
            mainAxisExtent: 128,
          ),
          itemCount: group.length,
          itemBuilder: (context, index) {
            final member = group[index];
            return _MemberCell(
              member: member,
              isOnline: shownOnline(member),
              nickname: controller.nickname(communityId, member.id),
              onTap: () => context.openChatUser(tabPath, member.id),
            );
          },
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Гишүүд')),
      body: members.isEmpty
          ? const EmptyState(
              'Гишүүн алга',
              'Коммунитийн мэдээлэл ачаалагдаагүй.',
              icon: Icons.group_outlined,
            )
          : ListenableBuilder(
              listenable: Listenable.merge([controller, profiles]),
              builder: (context, _) {
                final online = members.where(shownOnline).toList();
                final offline = members
                    .where((member) => !shownOnline(member))
                    .toList();
                return CustomScrollView(
                  slivers: [
                    if (online.isNotEmpty) ...section('Онлайн', online),
                    if (offline.isNotEmpty) ...section('Офлайн', offline),
                    const SliverPadding(padding: EdgeInsets.only(bottom: 90)),
                  ],
                );
              },
            ),
    );
  }
}

class _MemberCell extends StatelessWidget {
  const _MemberCell({
    required this.member,
    required this.isOnline,
    required this.nickname,
    required this.onTap,
  });

  final ChatUser member;
  final bool isOnline;
  final String? nickname;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: Column(
      children: [
        UserAvatar(
          member.avatarPath,
          size: 72,
          isOnline: isOnline,
          fallbackLabel: member.name,
        ),
        const SizedBox(height: 8),
        Text(
          nickname ?? member.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        // The real name stays findable once it has a nickname on top of it.
        if (nickname != null)
          Text(
            member.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.text.withValues(alpha: .6),
              fontSize: 12,
            ),
          ),
      ],
    ),
  );
}

/// Private nicknames: only the viewer sees them, in this room.
class CommunityNicknamesPage extends ConsumerWidget {
  const CommunityNicknamesPage({super.key, required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = communityRoster(ref.watch(chatRepositoryProvider));
    final controller = ref.watch(chatControllerProvider);

    Future<void> edit(ChatUser member) async {
      final value = await appSheet<String>(
        context,
        _NicknameForm(
          member: member,
          initial: controller.nickname(communityId, member.id),
        ),
      );
      if (value != null) controller.setNickname(communityId, member.id, value);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Хоч нэр')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => ListView.builder(
          padding: const EdgeInsets.only(top: 8, bottom: 90),
          itemCount: members.length,
          itemBuilder: (context, index) {
            final member = members[index];
            final nickname = controller.nickname(communityId, member.id);
            return ListTile(
              onTap: () => edit(member),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: UserAvatar(
                member.avatarPath,
                size: 44,
                fallbackLabel: member.name,
              ),
              title: Text(nickname ?? member.name),
              subtitle: Text(
                nickname == null ? 'Хоч нэр өгөх' : member.name,
                style: TextStyle(
                  color: AppColors.text.withValues(alpha: .6),
                  fontSize: 12,
                ),
              ),
              trailing: const Icon(
                Icons.edit_outlined,
                size: 20,
                color: AppColors.muted,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Pops with the new nickname; an empty string clears it.
class _NicknameForm extends StatefulWidget {
  const _NicknameForm({required this.member, required this.initial});

  final ChatUser member;
  final String? initial;

  @override
  State<_NicknameForm> createState() => _NicknameFormState();
}

class _NicknameFormState extends State<_NicknameForm> {
  late final _input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_input.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: sheetBarClearance(context)),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.member.name}-д хоч нэр өгөх',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _input,
          autofocus: true,
          maxLength: 24,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(hintText: widget.member.name),
        ),
        const SizedBox(height: 8),
        AppPrimaryButton(label: 'Хадгалах', onPressed: _save),
        if (widget.initial != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop(''),
            child: const Text('Хоч нэр арилгах'),
          ),
      ],
    ),
  );
}
