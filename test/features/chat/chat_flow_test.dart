import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_routes.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

({MockChatRepository repository, ChatController controller}) _chat() {
  final repository = MockChatRepository();
  final controller = ChatController(repository, autoReply: false);
  addTearDown(controller.dispose);
  return (repository: repository, controller: controller);
}

void main() {
  testWidgets('current user can switch Mad to Solar King', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final chat = _chat();
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(ChatRoutes.chat, 'you'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(chat.repository),
        chatControllerProvider.overrideWithValue(chat.controller),
      ],
    );

    expect(find.byKey(const ValueKey('avatar-decoration-mad')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('cosmetic-category-avatarDecoration')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mad'), findsOneWidget);
    expect(find.text('Solar King'), findsOneWidget);

    final solarCard = find.byKey(const ValueKey('cosmetic-avatar.solar-king'));
    await tester.ensureVisible(solarCard);
    await tester.pumpAndSettle();
    await tester.tap(solarCard);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('avatar-decoration-solar-king')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile shows identity and bio without shelves', (tester) async {
    final chat = _chat();
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(ChatRoutes.chat, 'sarnai'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(chat.repository),
        chatControllerProvider.overrideWithValue(chat.controller),
      ],
    );

    expect(find.text('Сарнай'), findsWidgets);
    expect(find.text('Romance & school мангад дуртай'), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-bio-text')), findsOneWidget);
    expect(find.text('Дуртай манга'), findsNothing);
    expect(find.text('Хуваалцсан тавиур'), findsNothing);
    expect(find.text('Уншиж буй'), findsNothing);
    expect(find.text('Мессеж бичих'), findsOneWidget);
  });

  testWidgets('message button on a profile opens a thread', (tester) async {
    final chat = _chat();
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(ChatRoutes.chat, 'bat'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(chat.repository),
        chatControllerProvider.overrideWithValue(chat.controller),
      ],
    );

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Мессеж бичих').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Мессеж бичих'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Бат'), findsWidgets);
  });

  testWidgets('group members link to profiles', (tester) async {
    final chat = _chat();
    await pumpDollsApp(
      tester,
      initialLocation: ChatRoutes.thread(ChatRoutes.chat, 'fantasy-club'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(chat.repository),
        chatControllerProvider.overrideWithValue(chat.controller),
      ],
    );

    await tester.tap(find.text('4 гишүүн'));
    await tester.pumpAndSettle();
    expect(find.text('Номин'), findsOneWidget);

    await tester.tap(find.text('Номин'));
    await tester.pumpAndSettle();
    expect(find.text('Fantasy ертөнцөд төөрсөн'), findsOneWidget);
  });
}
