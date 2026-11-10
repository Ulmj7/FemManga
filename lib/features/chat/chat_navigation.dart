import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../profile/profile_routes.dart';
import 'chat_routes.dart';
import 'domain/chat_conversation.dart';
import 'domain/chat_repository.dart';
import 'domain/chat_user.dart';

export 'application/chat_controller.dart';
export 'domain/chat_conversation.dart';
export 'domain/chat_repository.dart';
export 'domain/chat_user.dart';

/// Cross-feature navigation for chat. Other features open chat and read
/// shared mock users only through this file and [ChatRoutes] — never by
/// importing chat screens or data directly (see module boundary rules).
extension ChatNavigation on BuildContext {
  void openThread(String tabPath, String conversationId) =>
      push(ChatRoutes.thread(tabPath, conversationId));

  void openCommunity(String tabPath, String communityId) =>
      push(ChatRoutes.community(tabPath, communityId));

  void openSeriesChat(String mangaId) =>
      openCommunity(ChatRoutes.chat, 'community-$mangaId');

  void openChatUser(String tabPath, String userId) =>
      push(ProfileRoutes.location(tabPath, userId));
}

/// Shared mock-user access for other features (profiles, member lists).
/// Uses [ref.read] so helpers work both in builds and in callbacks.
ChatUser? readChatUser(WidgetRef ref, String id) {
  final account = ref.read(currentAccountChatUserProvider);
  return account?.id == id
      ? account
      : ref.read(chatRepositoryProvider).findUser(id);
}

String readCurrentUserId(WidgetRef ref) =>
    ref.read(currentAccountChatUserProvider)?.id ??
    ref.read(chatRepositoryProvider).currentUserId;

/// Whether private conversations exist, which is what opening a chat with
/// another user needs. A server-backed chat documents only community rooms.
bool readChatSupportsGroups(WidgetRef ref) =>
    ref.read(chatRepositoryProvider).supportsGroups;

Future<ChatConversation> ensureGroupChat(
  WidgetRef ref, {
  required List<String> memberIds,
  required String title,
}) => ref
    .read(chatRepositoryProvider)
    .ensureGroup(memberIds: memberIds, title: title);
