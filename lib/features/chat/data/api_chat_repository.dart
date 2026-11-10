import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/network/api_failure.dart';
import '../domain/chat_community.dart';
import '../domain/chat_conversation.dart';
import '../domain/chat_message.dart';
import '../domain/chat_repository.dart';
import '../domain/chat_user.dart';
import '../domain/live_chat.dart';
import 'chat_api.dart';

/// Everything held about one room's history.
class _Room {
  final view = RoomHistory();
  final messages = <ChatMessage>[];
  final ids = <String>{};

  /// Bumped by every (re)load. A page requested earlier is dropped on arrival.
  int epoch = 0;
  Future<void>? loading;
}

/// Chat served by the API: community rooms and their history.
///
/// Screens build from what is held here, so reads are synchronous; the
/// [LiveChat] methods fetch and report how that went. Every request is tagged
/// with the session it was made in, so a response that arrives after a sign-out
/// or an account change can never overwrite newer state.
///
/// The documented API has rooms and messages only. There are no private groups,
/// reactions, member rosters, unread counts or typing events, so none are
/// invented here. New messages from other people arrive when a room is loaded
/// again: realtime delivery needs the separate Socket.IO contract.
class ApiChatRepository extends ChangeNotifier
    implements ChatRepository, LiveChat {
  ApiChatRepository({required this.api, this._currentUserId});

  final ChatApi api;
  final String? Function()? _currentUserId;

  final Map<String, ChatCommunity> _communities = {};
  List<String> _listed = const [];
  final Map<String, _Room> _rooms = {};
  final Map<String, ChatUser> _users = {};
  final Set<String> _sending = {}, _deleting = {};
  ChatLoad _roomsStatus = ChatLoad.idle;
  ApiFailure? _roomsError;
  Future<void>? _roomsLoading;
  String? _boundUser;
  int _generation = 0;
  bool _disposed = false;

  bool _stale(int generation) => _disposed || generation != _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- account -----------------------------------------------------------

  /// A new account (or none) sees none of the previous account's chat.
  void bindUser(String? userId) {
    if (_boundUser == userId) return;
    _boundUser = userId;
    reset();
  }

  void reset() {
    _generation++;
    _communities.clear();
    _listed = const [];
    _rooms.clear();
    _users.clear();
    _sending.clear();
    _deleting.clear();
    _roomsStatus = ChatLoad.idle;
    _roomsError = null;
    _roomsLoading = null;
    _notify();
  }

  // ---- ChatRepository ----------------------------------------------------

  @override
  String get currentUserId => _currentUserId?.call() ?? '';

  @override
  bool get supportsGroups => false;

  @override
  List<ChatUser> users() => List.unmodifiable(_users.values);

  @override
  ChatUser? findUser(String id) => _users[id];

  @override
  List<ChatConversation> conversations() => const [];

  @override
  ChatConversation? findConversation(String id) => null;

  @override
  List<ChatCommunity> communities() => [
    for (final id in _listed) ?_communities[id],
  ];

  @override
  ChatCommunity? findCommunity(String id) => _communities[id];

  @override
  List<ChatMessage> messages(String conversationId) =>
      List.unmodifiable(_rooms[conversationId]?.messages ?? const []);

  /// Reactions are not part of the chat API, so there is nothing to store.
  @override
  void updateMessage(ChatMessage message) {}

  @override
  Future<ChatConversation> ensureGroup({
    required List<String> memberIds,
    required String title,
  }) =>
      Future.error(const ApiFailure('Хувийн чат одоогоор дэмжигдээгүй байна.'));

  // ---- rooms -------------------------------------------------------------

  @override
  ChatLoad get roomsStatus => _roomsStatus;

  @override
  ApiFailure? get roomsError => _roomsError;

  @override
  void ensureRooms() {
    if (_roomsStatus != ChatLoad.idle) return;
    final generation = _generation;
    scheduleMicrotask(() {
      if (_stale(generation) || _roomsStatus != ChatLoad.idle) return;
      unawaited(loadRooms());
    });
  }

  @override
  Future<void> loadRooms() {
    final pending = _roomsLoading;
    if (pending != null) return pending;
    late final Future<void> run;
    run = _loadRooms().whenComplete(() {
      if (identical(_roomsLoading, run)) _roomsLoading = null;
    });
    return _roomsLoading = run;
  }

  Future<void> _loadRooms() async {
    final generation = _generation;
    if (_roomsStatus != ChatLoad.ready) {
      _roomsStatus = ChatLoad.loading;
      _roomsError = null;
      _notify();
    }
    try {
      final rooms = await api.rooms();
      if (_stale(generation)) return;
      final listed = <String>[];
      final seen = <String>{};
      for (final room in rooms) {
        if (!seen.add(room.id)) continue;
        listed.add(room.id);
        _communities[room.id] = _community(room, _communities[room.id]);
      }
      _listed = listed;
      _roomsStatus = ChatLoad.ready;
      _roomsError = null;
    } on ApiFailure catch (error) {
      if (_stale(generation)) return;
      _roomsError = error;
      // A refresh that fails keeps the list that is already on screen.
      if (_roomsStatus != ChatLoad.ready) _roomsStatus = ChatLoad.failed;
    }
    _notify();
  }

  /// A room the server let the viewer into is not marked premium again: the
  /// server decides access.
  ChatCommunity _community(ChatRoomSummary room, ChatCommunity? known) =>
      ChatCommunity(
        id: room.id,
        mangaId: room.id,
        memberCount: room.memberCount ?? known?.memberCount,
        isPremium: false,
        title: room.title ?? known?.title,
        thumbnailUrl: room.thumbnailUrl ?? known?.thumbnailUrl,
      );

  // ---- one room ----------------------------------------------------------

  _Room _room(String id) => _rooms.putIfAbsent(id, _Room.new);

  @override
  RoomHistory history(String roomId) => _room(roomId).view;

  @override
  void ensureRoom(String roomId) {
    final room = _room(roomId);
    if (room.view.status != ChatLoad.idle) return;
    final generation = _generation;
    scheduleMicrotask(() {
      if (_stale(generation) || room.view.status != ChatLoad.idle) return;
      unawaited(loadRoom(roomId));
    });
  }

  @override
  Future<void> loadRoom(String roomId) {
    final room = _room(roomId);
    final pending = room.loading;
    if (pending != null) return pending;
    late final Future<void> run;
    run = _loadRoom(roomId, room).whenComplete(() {
      if (identical(room.loading, run)) room.loading = null;
    });
    return room.loading = run;
  }

  Future<void> _loadRoom(String roomId, _Room room) async {
    final generation = _generation;
    final epoch = ++room.epoch;
    final view = room.view;
    final held = view.status == ChatLoad.ready;
    // What was on screen when the request left, to tell a message deleted
    // since from one that arrived while the request was in flight.
    final heldBefore = held ? {...room.ids} : const <String>{};
    if (!held) {
      view
        ..status = ChatLoad.loading
        ..error = null;
      _notify();
    }
    // The details only supply the member count and a name; the messages decide
    // whether the room opens, so a failure here is not the room's failure.
    final details = api
        .room(roomId)
        .then<ChatRoomSummary?>(
          (summary) => summary,
          onError: (Object _) => null,
        );
    ChatMessagePage? page;
    ApiFailure? failure;
    try {
      page = await api.messages(roomId);
    } on ApiFailure catch (error) {
      failure = error;
    }
    final summary = await details;
    if (_stale(generation) || room.epoch != epoch) return;
    view.loadingOlder = false;
    if (page == null) {
      view.error = failure;
      if (!held) view.status = ChatLoad.failed;
    } else {
      // The room exists and is open to the viewer, even if the list or the
      // details did not say so.
      _communities[roomId] = summary != null
          ? _community(summary, _communities[roomId])
          : _communities[roomId] ??
                ChatCommunity(id: roomId, mangaId: roomId, isPremium: false);
      final fresh = [for (final item in page.items) _message(roomId, item)];
      // A refresh that overlaps what is held only adds what is new, and keeps
      // the cursor that leads to older messages. Without overlap there may be
      // a gap, so the page replaces everything.
      if (held && fresh.any((message) => room.ids.contains(message.id))) {
        _dropDeleted(room, fresh, heldBefore);
      } else {
        room.messages.clear();
        room.ids.clear();
        view.nextCursor = page.nextCursor;
      }
      _add(room, fresh);
      view
        ..status = ChatLoad.ready
        ..error = null;
    }
    _notify();
  }

  @override
  Future<void> loadOlder(String roomId) async {
    final room = _room(roomId);
    final view = room.view;
    final cursor = view.nextCursor;
    if (cursor == null || view.loadingOlder || view.status != ChatLoad.ready) {
      return;
    }
    final generation = _generation, epoch = room.epoch;
    view
      ..loadingOlder = true
      ..olderError = null;
    _notify();
    ChatMessagePage? page;
    ApiFailure? failure;
    try {
      page = await api.messages(roomId, cursor: cursor);
    } on ApiFailure catch (error) {
      failure = error;
    }
    if (_stale(generation) || room.epoch != epoch) return;
    view.loadingOlder = false;
    if (page == null) {
      view.olderError = failure;
    } else {
      final added = _add(room, [
        for (final item in page.items) _message(roomId, item),
      ]);
      // A page that adds nothing ends the list, so a server that repeats a
      // cursor can never keep the screen paging forever.
      view.nextCursor = added == 0 || page.nextCursor == cursor
          ? null
          : page.nextCursor;
    }
    _notify();
  }

  ChatMessage _message(String roomId, ChatApiMessage item, {String? sender}) {
    final author = item.authorId.isNotEmpty ? item.authorId : sender ?? '';
    if (author.isNotEmpty) {
      _users[author] = ChatUser(
        id: author,
        name: item.authorName,
        avatarPath: item.authorAvatar ?? '',
      );
    }
    return ChatMessage(
      id: item.id,
      conversationId: roomId,
      senderId: author,
      text: item.content,
      sentAt: item.createdAt,
      replyToId: item.replyToId,
      replyPreview: item.replyName != null || item.replyText != null
          ? ChatReplyPreview(senderName: item.replyName, text: item.replyText)
          : null,
    );
  }

  /// Adds messages not held yet and returns how many were new. The API does
  /// not document the order of a page, so the list is kept oldest first by
  /// time, and equal times keep the order they arrived in.
  /// Inside the span a fresh page covers, a message that was held before the
  /// request and is no longer listed has been deleted. Older ones stay: the
  /// page does not reach them.
  void _dropDeleted(
    _Room room,
    List<ChatMessage> fresh,
    Set<String> heldBefore,
  ) {
    final listed = {for (final message in fresh) message.id};
    final from = fresh
        .map((message) => message.sentAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final gone = {
      for (final message in room.messages)
        if (heldBefore.contains(message.id) &&
            !listed.contains(message.id) &&
            message.sentAt.isAfter(from))
          message.id,
    };
    if (gone.isEmpty) return;
    room.messages.removeWhere((message) => gone.contains(message.id));
    room.ids.removeAll(gone);
  }

  int _add(_Room room, Iterable<ChatMessage> messages) {
    final before = room.messages.length;
    for (final message in messages) {
      if (room.ids.add(message.id)) room.messages.add(message);
    }
    final added = room.messages.length - before;
    if (added > 0) {
      final order = {
        for (var i = 0; i < room.messages.length; i++) room.messages[i].id: i,
      };
      room.messages.sort((a, b) {
        final byTime = a.sentAt.compareTo(b.sentAt);
        return byTime != 0 ? byTime : order[a.id]!.compareTo(order[b.id]!);
      });
    }
    return added;
  }

  // ---- writing -----------------------------------------------------------

  @override
  bool isSending(String roomId) => _sending.contains(roomId);

  /// Posts to the room. A second message waits until the first is answered,
  /// and nothing is ever sent again on its own: a repeated POST can create a
  /// second message. When no answer arrives the message may have been saved, so
  /// the room is read again instead.
  @override
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String? replyToId,
  }) async {
    if (!_sending.add(conversationId)) {
      throw const ApiFailure('Өмнөх мессежийг илгээж байна. Түр хүлээнэ үү.');
    }
    _notify();
    final generation = _generation;
    try {
      final created = await api.send(
        conversationId,
        content: text,
        replyToId: replyToId,
      );
      if (!_stale(generation)) {
        _add(_room(conversationId), [
          _message(conversationId, created, sender: currentUserId),
        ]);
      }
    } on ApiFailure catch (error) {
      if (!_stale(generation) && sendMayHaveSucceeded(error)) {
        unawaited(loadRoom(conversationId));
      }
      rethrow;
    } finally {
      _sending.remove(conversationId);
      _notify();
    }
  }

  @override
  bool canDelete(ChatMessage message) =>
      message.senderId.isNotEmpty && message.senderId == currentUserId;

  /// Deletes the viewer's own message. A message the server no longer has is
  /// gone either way, so it disappears here too.
  @override
  Future<void> deleteMessage(ChatMessage message) async {
    if (!_deleting.add(message.id)) return;
    final generation = _generation;
    try {
      await api.deleteMessage(message.id);
      if (!_stale(generation)) _forget(message);
    } on ApiFailure catch (error) {
      if (error.isNotFound) {
        if (!_stale(generation)) _forget(message);
        return;
      }
      // With no answer it may have gone: reading the room again shows which.
      if (error.outcomeUnknown && !_stale(generation)) {
        unawaited(loadRoom(message.conversationId));
      }
      rethrow;
    } finally {
      _deleting.remove(message.id);
      _notify();
    }
  }

  void _forget(ChatMessage message) {
    final room = _rooms[message.conversationId];
    if (room == null || !room.ids.remove(message.id)) return;
    room.messages.removeWhere((item) => item.id == message.id);
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
