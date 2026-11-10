import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets.dart';
import '../../chat_navigation.dart';
import '../../domain/chat_message.dart';
import '../../domain/live_chat.dart';
import 'chat_failure_view.dart';
import 'conversation_view.dart';

/// History plus composer for one conversation, with the reply and reaction
/// state that both belong to.
///
/// Private threads and community rooms differ only in their header and in
/// whether the viewer may post, so they share this body rather than each
/// keeping a copy of the input handling.
///
/// Against a server ([LiveChat]) the history arrives asynchronously, so the
/// body also shows loading, failure and empty states, loads earlier messages
/// on request, and offers deleting the viewer's own messages. There are no
/// reactions: the chat API has none.
class ConversationBody extends ConsumerStatefulWidget {
  const ConversationBody({
    super.key,
    required this.conversationId,
    this.canPost = true,
    this.flat = false,
    this.onSenderTap,
  });

  final String conversationId;

  /// The community-room look: avatar-and-name rows instead of bubbles.
  final bool flat;

  /// Called with a sender id when their avatar or name is tapped.
  final void Function(String senderId)? onSenderTap;

  /// False renders the history read-only, with no composer — what a locked
  /// community room shows behind its lock panel.
  final bool canPost;

  @override
  ConsumerState<ConversationBody> createState() => _ConversationBodyState();
}

class _ConversationBodyState extends ConsumerState<ConversationBody> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  ChatMessage? _replyTo;

  /// A message from this composer is being sent.
  bool _sending = false;

  /// The newest message on screen. Scroll down only when it changes: earlier
  /// messages joining the top of the history, or a reaction, must not move the
  /// view.
  String? _lastTail;

  /// How close to the top, in pixels, the view must be to ask for earlier
  /// messages.
  static const _loadOlderWithin = 120.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_nearTop);
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom({required bool animated}) {
    // A room opened underneath one of its tools has no layout yet.
    if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final position = _scroll.position;
    if (animated) {
      position
          .animateTo(
            position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          )
          .whenComplete(_stickToBottom);
    } else {
      position.jumpTo(position.maxScrollExtent);
      _stickToBottom();
    }
  }

  /// A list builds only what is near the screen, so its length is an estimate
  /// until the rest has been laid out and the first trip to the bottom can stop
  /// short of it. Look again for a few frames, until the bottom stays put.
  void _stickToBottom([int frames = 4]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (_scroll.position.pixels >= end - 0.5) return;
      _scroll.jumpTo(end);
      if (frames > 1) _stickToBottom(frames - 1);
    });
  }

  void _nearTop() {
    final live = ref.read(liveChatProvider);
    // Only the viewer's own scrolling toward the top asks for more. The room
    // also scrolls itself, to the newest message, and in a short history that
    // can pass close to the top: it must never count as a request.
    if (live == null ||
        !_scroll.hasClients ||
        _scroll.position.userScrollDirection != ScrollDirection.forward ||
        _scroll.position.pixels > _loadOlderWithin) {
      return;
    }
    final room = live.history(widget.conversationId);
    // After a failure the viewer asks again, so a broken connection is not
    // retried on every scroll.
    if (room.hasMore && !room.loadingOlder && room.olderError == null) {
      unawaited(_loadOlder(live));
    }
  }

  Future<void> _loadOlder(LiveChat live) async {
    if (!_scroll.hasClients) return;
    final extent = _scroll.position.maxScrollExtent;
    final offset = _scroll.position.pixels;
    await live.loadOlder(widget.conversationId);
    if (!mounted) return;
    // Earlier messages joined above the one being read; keep that one where
    // it was instead of letting the view jump.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final grown = _scroll.position.maxScrollExtent - extent;
      if (grown > 0) _scroll.jumpTo(offset + grown);
    });
  }

  void _showFailure(Object error, {bool sending = false}) {
    final String message;
    if (error is ApiFailure) {
      // No answer arrived, so the message may have been saved after all.
      message = sending && sendMayHaveSucceeded(error)
          ? 'Мессеж илгээгдсэн эсэх тодорхойгүй. Түүхийг шалгаад дахин илгээнэ үү.'
          : error.message;
    } else {
      message = 'Үйлдэл амжилтгүй боллоо. Дахин оролдоно уу.';
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send(ChatController controller) async {
    if (_sending) return;
    final text = _input.text;
    if (text.trim().isEmpty) return;
    final reply = _replyTo;
    _input.clear();
    setState(() {
      _replyTo = null;
      _sending = true;
    });
    try {
      await controller.send(widget.conversationId, text, replyToId: reply?.id);
    } catch (error) {
      if (!mounted) return;
      // The words are not lost: they go back into the field to be sent again.
      // Nothing can have been typed meanwhile, as the field waits for the answer.
      _input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      setState(() => _replyTo = reply);
      _showFailure(error, sending: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openActions(
    ChatController controller,
    LiveChat? live,
    ChatMessage message,
  ) async {
    final action = await messageActions(
      context,
      reactions: live == null,
      canDelete: live?.canDelete(message) ?? false,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case ReactWith(:final emoji):
        controller.toggleReaction(
          conversationId: widget.conversationId,
          messageId: message.id,
          emoji: emoji,
        );
      case ReplyTo():
        setState(() => _replyTo = message);
      case DeleteMessage():
        if (live != null) await _confirmDelete(live, message);
    }
  }

  Future<void> _confirmDelete(LiveChat live, ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Мессежийг устгах уу?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Болих'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Устгах'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await live.deleteMessage(message);
    } catch (error) {
      if (mounted) _showFailure(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(chatRepositoryProvider);
    final controller = ref.watch(chatControllerProvider);
    final live = ref.watch(liveChatProvider);

    return ListenableBuilder(
      listenable: Listenable.merge([controller, ?live]),
      builder: (context, _) {
        if (controller.unread(widget.conversationId) > 0) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => controller.markRead(widget.conversationId),
          );
        }
        final history = controller.messages(widget.conversationId);
        RoomHistory? room;
        if (live != null) {
          live.ensureRoom(widget.conversationId);
          room = live.history(widget.conversationId);
          // Nothing to show yet: say why, instead of an empty list.
          if (history.isEmpty && room.status != ChatLoad.ready) {
            return room.status == ChatLoad.failed
                ? ChatFailureView(
                    room.error ?? const ApiFailure('Чат ачаалж чадсангүй.'),
                    onRetry: () => live.loadRoom(widget.conversationId),
                  )
                : const ChatLoadingView();
          }
        }
        final tail = history.isEmpty ? null : history.last.id;
        if (tail != _lastTail) {
          // Opening a room shows its newest message at once; later ones glide.
          final opening = _lastTail == null;
          _lastTail = tail;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _scrollToBottom(animated: !opening),
          );
        }
        // The viewer's nicknames win over real names wherever a name shows.
        String? nameOf(String id) {
          final user = repository.findUser(id);
          return user == null
              ? null
              : controller.displayName(widget.conversationId, user);
        }

        final typingId = controller.typingSender(widget.conversationId);
        final typingName = typingId == null ? null : nameOf(typingId);

        return Column(
          children: [
            Expanded(
              child: live != null && history.isEmpty
                  ? const Center(
                      child: EmptyState(
                        'Мессеж алга',
                        'Эхний мессежийг та бичээрэй.',
                        icon: Icons.chat_bubble_outline,
                      ),
                    )
                  : MessageList(
                      scrollController: _scroll,
                      messages: history,
                      currentUserId: repository.currentUserId,
                      nameOf: nameOf,
                      typingName: typingName,
                      flat: widget.flat,
                      avatarOf: (id) => repository.findUser(id)?.avatarPath,
                      onSenderTap: widget.onSenderTap,
                      header: live == null || room == null
                          ? null
                          : _OlderMessages(
                              room: room,
                              onLoad: () => unawaited(_loadOlder(live)),
                            ),
                      onLongPress: widget.canPost
                          ? (message) => _openActions(controller, live, message)
                          : null,
                      onReactionTap: widget.canPost && live == null
                          ? (message, emoji) => controller.toggleReaction(
                              conversationId: widget.conversationId,
                              messageId: message.id,
                              emoji: emoji,
                            )
                          : null,
                    ),
            ),
            if (widget.canPost)
              MessageComposer(
                controller: _input,
                onSend: () => _send(controller),
                sending:
                    _sending ||
                    (live?.isSending(widget.conversationId) ?? false),
                replyToName: _replyTo == null
                    ? null
                    : nameOf(_replyTo!.senderId),
                replyToText: _replyTo?.text,
                onCancelReply: () => setState(() => _replyTo = null),
              ),
          ],
        );
      },
    );
  }
}

/// The top of a server-backed history: a control for earlier messages while
/// there are some, and nothing once the beginning is reached.
class _OlderMessages extends StatelessWidget {
  const _OlderMessages({required this.room, required this.onLoad});

  final RoomHistory room;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    if (room.loadingOlder) {
      return const SizedBox(
        height: 56,
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (!room.hasMore) return const SizedBox.shrink();
    final failure = room.olderError;
    return SizedBox(
      height: 56,
      child: Center(
        child: TextButton.icon(
          onPressed: onLoad,
          icon: Icon(
            failure == null ? Icons.expand_less : Icons.refresh_rounded,
            color: AppColors.gold,
          ),
          label: Text(
            failure == null ? 'Өмнөх мессежүүд' : 'Дахин оролдох',
            style: const TextStyle(color: AppColors.gold),
          ),
        ),
      ),
    );
  }
}
