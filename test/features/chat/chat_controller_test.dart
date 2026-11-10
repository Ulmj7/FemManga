import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/empty_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

ChatController _controller({bool autoReply = false}) {
  final repository = MockChatRepository();
  final controller = ChatController(repository, autoReply: autoReply);
  addTearDown(controller.dispose);
  return controller;
}

void main() {
  test('seed provides users, groups and history', () {
    final repository = MockChatRepository();
    expect(repository.users().length, 8);
    expect(repository.conversations().length, 3);
    expect(repository.messages('fantasy-club').length, 3);
    expect(repository.findUser('sarnai')?.name, 'Сарнай');
  });

  test('send appends a message and ignores blank input', () async {
    final controller = _controller();
    final before = controller.messages('romance-corner').length;
    await controller.send('romance-corner', '  Сайн байна уу  ');
    expect(controller.messages('romance-corner').length, before + 1);
    expect(controller.messages('romance-corner').last.text, 'Сайн байна уу');
    await controller.send('romance-corner', '   ');
    expect(controller.messages('romance-corner').length, before + 1);
  });

  test('incoming messages raise unread until marked read', () {
    final controller = _controller();
    expect(controller.unread('fantasy-club'), 0);
    controller.debugIncoming(
      conversationId: 'fantasy-club',
      senderId: 'bat',
      text: 'Сайн уу?',
    );
    expect(controller.unread('fantasy-club'), 1);
    expect(controller.totalUnread, 1);
    controller.markRead('fantasy-club');
    expect(controller.unread('fantasy-club'), 0);
    expect(controller.totalUnread, 0);
  });

  test('ensureGroup reuses a group with the same members', () async {
    final repository = MockChatRepository();
    final group = await repository.ensureGroup(
      memberIds: ['you', 'sarnai', 'khulan'],
      title: 'Шинэ',
    );
    expect(group.id, 'romance-corner');
    expect(repository.conversations().length, 3);
  });

  test('ensureGroup creates a group for unknown member sets', () async {
    final repository = MockChatRepository();
    final group = await repository.ensureGroup(
      memberIds: ['you', 'erdene'],
      title: 'Эрдэнэ',
    );
    expect(group.memberIds, ['you', 'erdene']);
    expect(repository.conversations().length, 4);
    expect(repository.messages(group.id), isEmpty);
  });

  test('empty repository exposes no data', () async {
    const repository = EmptyChatRepository();
    expect(repository.users(), isEmpty);
    expect(repository.conversations(), isEmpty);
    expect(repository.messages('nope'), isEmpty);
    await repository.sendMessage(
      conversationId: 'nope',
      senderId: 'you',
      text: 'hi',
    );
  });

  test('nicknames and notifications survive a restart', () async {
    final store = LocalState(InMemoryStorage());
    ChatController open() {
      final controller = ChatController(
        MockChatRepository(),
        autoReply: false,
        localState: store,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    final first = open();
    expect(first.notifications('room'), isTrue);
    first.setNotifications('room', false);
    first.setNickname('room', 'sarnai', '  Сар  ');
    first.setNickname('room', 'bat', 'Батаа');
    first.setNickname('room', 'bat', '   ');

    final second = open();
    expect(second.notifications('room'), isFalse);
    expect(second.nickname('room', 'sarnai'), 'Сар');
    expect(second.nickname('room', 'bat'), isNull);
    expect(second.notifications('other'), isTrue);
  });

  test('reacting keeps the media a message carries', () {
    final repository = MockChatRepository();
    final controller = ChatController(repository, autoReply: false);
    addTearDown(controller.dispose);
    const room = 'community-moonlit-heir';
    final shared = repository
        .messages(room)
        .firstWhere((message) => message.attachments.isNotEmpty);

    controller.toggleReaction(
      conversationId: room,
      messageId: shared.id,
      emoji: '🔥',
    );

    final after = repository
        .messages(room)
        .firstWhere((message) => message.id == shared.id);
    expect(after.reactions['🔥'], {'you'});
    expect(after.attachments.length, shared.attachments.length);
  });
}
