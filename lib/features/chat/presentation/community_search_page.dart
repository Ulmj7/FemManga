import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../chat_navigation.dart';
import '../domain/chat_message.dart';

/// Finds messages in one room by the words in them, newest first.
class CommunitySearchPage extends ConsumerStatefulWidget {
  const CommunitySearchPage({super.key, required this.communityId});

  final String communityId;

  @override
  ConsumerState<CommunitySearchPage> createState() =>
      _CommunitySearchPageState();
}

class _CommunitySearchPageState extends ConsumerState<CommunitySearchPage> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(chatRepositoryProvider);
    final controller = ref.watch(chatControllerProvider);
    final needle = _input.text.trim();
    final hits = needle.isEmpty
        ? const <ChatMessage>[]
        : [
            for (final message
                in controller.messages(widget.communityId).reversed)
              if (message.text.toLowerCase().contains(needle.toLowerCase()))
                message,
          ];

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _input,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Мессеж хайх…',
            border: InputBorder.none,
            filled: false,
          ),
        ),
        actions: [
          if (needle.isNotEmpty)
            IconButton(
              tooltip: 'Арилгах',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_input.clear),
            ),
        ],
      ),
      body: needle.isEmpty
          ? const Center(
              child: EmptyState(
                'Мессеж хайх',
                'Коммунитид бичигдсэн мессежийг үгээр нь хайна.',
                icon: Icons.search,
              ),
            )
          : hits.isEmpty
          ? Center(
              child: EmptyState(
                'Илэрц олдсонгүй',
                '"$needle" гэсэн үгтэй мессеж алга.',
                icon: Icons.search_off,
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 90),
              itemCount: hits.length,
              itemBuilder: (context, index) {
                final message = hits[index];
                final sender = repository.findUser(message.senderId);
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      UserAvatar(
                        sender?.avatarPath ?? '',
                        size: 40,
                        fallbackLabel: sender?.name ?? '?',
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    sender == null
                                        ? ''
                                        : controller.displayName(
                                            widget.communityId,
                                            sender,
                                          ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  _stamp(message.sentAt),
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text.rich(_highlight(message.text, needle)),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

String _stamp(DateTime at) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(at.month)}.${two(at.day)} ${two(at.hour)}:${two(at.minute)}';
}

/// [text] with every case-insensitive occurrence of [needle] in gold.
TextSpan _highlight(String text, String needle) {
  final spans = <TextSpan>[];
  var cursor = 0;
  for (final match in RegExp(
    RegExp.escape(needle),
    caseSensitive: false,
  ).allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    spans.add(
      TextSpan(
        text: text.substring(match.start, match.end),
        style: const TextStyle(
          color: AppColors.gold,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    cursor = match.end;
  }
  if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
  return TextSpan(children: spans);
}
