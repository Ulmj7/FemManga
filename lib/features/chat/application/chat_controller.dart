import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local_state.dart';
import '../data/mock_chat_repository.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/chat_user.dart';
import '../domain/live_chat.dart';

/// UI state for group chat: unread counts, typing indicators and the
/// simulated realtime feed. The repository owns message storage; this
/// controller owns everything the backend will eventually push over a
/// socket (presence, typing, incoming messages). It also holds the viewer's
/// per-room choices (nicknames, notifications), which survive restarts through
/// [LocalState] when one is supplied.
///
/// The simulated feed exists only for [MockChatRepository]. Against a server
/// nothing is made up: what the controller shows is what the repository holds.
class ChatController extends ChangeNotifier {
  ChatController(
    this._repository, {
    this.replyDelay = const Duration(seconds: 2),
    this.autoReply = true,
    this._localState,
  }) {
    _restore();
    // Screens listen to this controller, so a repository that loads from a
    // server reaches them through it.
    if (_repository case final LiveChat live) live.addListener(notifyListeners);
  }

  final ChatRepository _repository;
  final LocalState? _localState;

  /// Delay before a simulated group-member reply. Tests use zero/false.
  final Duration replyDelay;
  final bool autoReply;

  final Map<String, int> _unread = {};
  final Map<String, String?> _typingSender = {};
  final Map<String, Timer> _timers = {};
  int _replyIndex = 0;

  static const cannedReplies = <String>[
    'Тийм шүү, санал нэг байна!',
    'Шинэ бүлэг гарахаар мэдэгдээрэй',
    'Би одоо уншиж байна, дараа сэтгэгдлээ хуваалцъя',
    'Сайхан сэдэв байна',
  ];

  static const _prefsKey = 'chat.rooms';

  final Map<String, bool> _notify = {};
  final Map<String, Map<String, String>> _nicknames = {};

  /// Whether new messages in [roomId] should reach the phone. On by default.
  bool notifications(String roomId) => _notify[roomId] ?? true;

  void setNotifications(String roomId, bool enabled) {
    _notify[roomId] = enabled;
    _persist();
  }

  /// The viewer's private nickname for [userId] in [roomId], if they set one.
  String? nickname(String roomId, String userId) => _nicknames[roomId]?[userId];

  /// What the viewer sees for [user] in [roomId]: the nickname, else the name.
  String displayName(String roomId, ChatUser user) =>
      nickname(roomId, user.id) ?? user.name;

  /// A blank [value] clears the nickname.
  void setNickname(String roomId, String userId, String value) {
    final nick = value.trim();
    final room = _nicknames.putIfAbsent(roomId, () => {});
    if (nick.isEmpty) {
      room.remove(userId);
    } else {
      room[userId] = nick;
    }
    _persist();
  }

  void _restore() {
    final saved = _localState?.feature(_prefsKey);
    if (saved == null) return;
    if (saved['notify'] case final Map notify) {
      for (final MapEntry(:key, :value) in notify.entries) {
        if (key is String && value is bool) _notify[key] = value;
      }
    }
    if (saved['nicknames'] case final Map rooms) {
      for (final MapEntry(:key, :value) in rooms.entries) {
        if (key is! String || value is! Map) continue;
        _nicknames[key] = {
          for (final MapEntry(key: id, value: nick) in value.entries)
            if (id is String && nick is String) id: nick,
        };
      }
    }
  }

  void _persist() {
    _localState?.setFeature(_prefsKey, {
      'notify': _notify,
      'nicknames': _nicknames,
    });
    notifyListeners();
  }

  bool get _simulates => _repository is MockChatRepository;

  int unread(String conversationId) => _unread[conversationId] ?? 0;

  int get totalUnread => _unread.values.fold(0, (a, b) => a + b);

  /// Sender currently "typing" in [conversationId], if any.
  String? typingSender(String conversationId) => _typingSender[conversationId];

  List<ChatMessage> messages(String conversationId) =>
      _repository.messages(conversationId);

  Future<void> send(
    String conversationId,
    String rawText, {
    String? replyToId,
  }) async {
    final text = rawText.trim();
    if (text.isEmpty) return;
    await _repository.sendMessage(
      conversationId: conversationId,
      senderId: _repository.currentUserId,
      text: text,
      replyToId: replyToId,
    );
    markRead(conversationId);
    notifyListeners();
    _scheduleSimulatedReply(conversationId);
  }

  void toggleReaction({
    required String conversationId,
    required String messageId,
    required String emoji,
  }) {
    final message = _repository
        .messages(conversationId)
        .where((item) => item.id == messageId)
        .firstOrNull;
    if (message == null) return;
    final reactions = {
      for (final entry in message.reactions.entries)
        entry.key: {...entry.value},
    };
    final users = reactions.putIfAbsent(emoji, () => <String>{});
    if (!users.add(_repository.currentUserId)) {
      users.remove(_repository.currentUserId);
    }
    if (users.isEmpty) reactions.remove(emoji);
    _repository.updateMessage(message.copyWith(reactions: reactions));
    notifyListeners();
  }

  void markRead(String conversationId) {
    if ((_unread[conversationId] ?? 0) != 0) {
      _unread[conversationId] = 0;
      notifyListeners();
    }
  }

  void _scheduleSimulatedReply(String conversationId) {
    // Made-up replies exist for the mock. Never against a server.
    if (!autoReply || !_simulates) return;
    _timers[conversationId]?.cancel();
    final conversation = _repository.findConversation(conversationId);
    final candidates =
        (conversation?.memberIds ??
                (_repository.findCommunity(conversationId) == null
                    ? const <String>[]
                    : _repository.users().map((user) => user.id)))
            .where((id) => id != _repository.currentUserId)
            .toList();
    if (candidates.isEmpty) return;
    final senderId = candidates[_replyIndex % candidates.length];
    _typingSender[conversationId] = senderId;
    notifyListeners();
    _timers[conversationId] = Timer(replyDelay, () {
      _typingSender[conversationId] = null;
      final repo = _repository;
      // Checked above: the simulated feed only ever writes to the mock.
      if (repo is MockChatRepository) {
        repo.append(
          ChatMessage(
            id: repo.nextMessageId(conversationId),
            conversationId: conversationId,
            senderId: senderId,
            text: cannedReplies[_replyIndex % cannedReplies.length],
            sentAt: DateTime.now(),
            status: MessageStatus.delivered,
          ),
        );
        _replyIndex++;
      }
      _unread[conversationId] = unread(conversationId) + 1;
      notifyListeners();
    });
  }

  /// Deterministic incoming message for tests and previews.
  @visibleForTesting
  void debugIncoming({
    required String conversationId,
    required String senderId,
    required String text,
  }) {
    final repo = _repository;
    if (repo is MockChatRepository) {
      repo.append(
        ChatMessage(
          id: repo.nextMessageId(conversationId),
          conversationId: conversationId,
          senderId: senderId,
          text: text,
          sentAt: DateTime.now(),
          status: MessageStatus.delivered,
        ),
      );
    }
    _unread[conversationId] = unread(conversationId) + 1;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_repository case final LiveChat live) {
      live.removeListener(notifyListeners);
    }
    for (final timer in _timers.values) {
      timer.cancel();
    }
    super.dispose();
  }
}

final chatControllerProvider = Provider<ChatController>(
  (ref) => throw UnimplementedError('Override at startup'),
);
