import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../domain/chat_message.dart';
import 'widgets/attachment_thumb.dart';

/// Every photo and video members shared in the room, newest first.
class CommunityMediaPage extends ConsumerWidget {
  const CommunityMediaPage({super.key, required this.communityId});

  final String communityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(chatControllerProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final shared = [
          for (final message in controller.messages(communityId).reversed)
            ...message.attachments,
        ];
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Медиа'),
              bottom: const TabBar(
                dividerColor: AppColors.fieldBorder,
                tabs: [
                  Tab(text: 'Зураг'),
                  Tab(text: 'Видео'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _MediaGrid(
                  shared.where((item) => !item.isVideo).toList(),
                  emptyTitle: 'Зураг алга',
                  emptyMessage: 'Гишүүдийн хуваалцсан зураг энд харагдана.',
                  emptyIcon: Icons.photo_library_outlined,
                ),
                _MediaGrid(
                  shared.where((item) => item.isVideo).toList(),
                  emptyTitle: 'Видео алга',
                  emptyMessage: 'Гишүүдийн хуваалцсан видео энд харагдана.',
                  emptyIcon: Icons.videocam_outlined,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MediaGrid extends StatelessWidget {
  const _MediaGrid(
    this.items, {
    required this.emptyTitle,
    required this.emptyMessage,
    required this.emptyIcon,
  });

  final List<ChatAttachment> items;
  final String emptyTitle, emptyMessage;
  final IconData emptyIcon;

  @override
  Widget build(BuildContext context) => items.isEmpty
      ? Center(child: EmptyState(emptyTitle, emptyMessage, icon: emptyIcon))
      : GridView.builder(
          padding: const EdgeInsets.only(top: 2, bottom: 90),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) =>
              AttachmentThumb(items[index], radius: 0),
        );
}
