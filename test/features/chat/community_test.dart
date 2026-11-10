import 'package:dollsmanga_mobile_app/core/entitlements.dart';
import 'package:dollsmanga_mobile_app/core/widgets/user_avatar.dart';
import 'package:dollsmanga_mobile_app/features/chat/application/chat_controller.dart';
import 'package:dollsmanga_mobile_app/features/chat/chat_routes.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/community_members_page.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/group_members_page.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/attachment_thumb.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/community_tile.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/community_message.dart';
import 'package:dollsmanga_mobile_app/features/chat/presentation/widgets/conversation_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

({MockChatRepository repository, ChatController controller}) _chat() {
  final repository = MockChatRepository();
  final controller = ChatController(repository, autoReply: false);
  addTearDown(controller.dispose);
  return (repository: repository, controller: controller);
}

// `pumpDollsApp` takes an untyped override list.
List<Object> _overrides(
  ({MockChatRepository repository, ChatController controller}) chat, {
  required bool isSubscriber,
}) => [
  chatRepositoryProvider.overrideWithValue(chat.repository),
  chatControllerProvider.overrideWithValue(chat.controller),
  entitlementsProvider.overrideWithValue(
    StaticEntitlements(isSubscriber: isSubscriber),
  ),
];

const _community = 'community-moonlit-heir';

void main() {
  group('community tile', () {
    testWidgets('a tap anywhere on the row opens the room', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 84,
                child: CommunityTile(
                  title: 'Test',
                  cover: null,
                  isLocked: false,
                  onTap: () => taps++,
                ),
              ),
            ),
          ),
        ),
      );

      final row = tester.getRect(find.byType(CommunityTile));
      for (final spot in [
        row.centerLeft + const Offset(40, 0),
        row.center,
        row.centerRight - const Offset(8, 0),
      ]) {
        await tester.tapAt(spot);
      }
      await tester.pump();

      expect(taps, 3);
    });

    test('member counts are abbreviated, not dumped raw', () {
      expect(formatMemberCount(940), '940');
      expect(formatMemberCount(4207), '4.2 мянга');
      expect(formatMemberCount(12480), '12 мянга');
    });
  });

  group('community room', () {
    testWidgets('a subscriber gets exactly one composer', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byIcon(Icons.send_outlined), findsOneWidget);
      expect(find.text('Дараагийн бүлэг хэзээ гарах бол?'), findsOneWidget);
    });

    testWidgets('without a subscription the room is readable but locked', (
      tester,
    ) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: false),
      );

      // The history stays on screen — the point of the lock panel is to show
      // what is being missed, not to hide it.
      expect(find.text('Дараагийн бүлэг хэзээ гарах бол?'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Захиалагчдад нээлттэй'), findsOneWidget);
    });
  });

  group('reactions and replies', () {
    test('toggling the same reaction twice restores the message', () {
      final chat = _chat();
      final before = chat.repository.messages(_community).first;
      expect(before.reactions, isEmpty);

      chat.controller.toggleReaction(
        conversationId: _community,
        messageId: before.id,
        emoji: '🔥',
      );
      final reacted = chat.repository.messages(_community).first;
      expect(reacted.reactions['🔥'], {'you'});

      chat.controller.toggleReaction(
        conversationId: _community,
        messageId: before.id,
        emoji: '🔥',
      );
      expect(chat.repository.messages(_community).first.reactions, isEmpty);
    });

    test('a reply records the message it answers', () async {
      final chat = _chat();
      final target = chat.repository.messages(_community).first;

      await chat.controller.send(
        _community,
        'Тун удахгүй',
        replyToId: target.id,
      );

      final sent = chat.repository.messages(_community).last;
      expect(sent.replyToId, target.id);
    });

    testWidgets('long-pressing a message offers reactions and reply', (
      tester,
    ) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.longPress(find.text('Дараагийн бүлэг хэзээ гарах бол?'));
      await tester.pumpAndSettle();

      expect(find.text('Хариулах'), findsOneWidget);
      for (final emoji in reactionPalette) {
        expect(find.text(emoji), findsOneWidget);
      }
    });
  });

  group('room feed', () {
    testWidgets('a run from one sender shares a single header', (tester) async {
      final chat = _chat();
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(chat, isSubscriber: true),
      );

      await chat.controller.send(_community, 'Нэг');
      await chat.controller.send(_community, 'Хоёр');
      await tester.pumpAndSettle();

      expect(find.text('Нэг'), findsOneWidget);
      expect(find.text('Хоёр'), findsOneWidget);
      expect(find.text('Та'), findsOneWidget);
      expect(find.text('Өнөөдөр'), findsOneWidget);
    });

    testWidgets('tapping a sender opens their profile', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.tap(find.text('Сарнай').first);
      await tester.pumpAndSettle();

      expect(find.byType(ProfilePage), findsOneWidget);
    });

    testWidgets('the list shows unread only when there is some', (
      tester,
    ) async {
      final chat = _chat();
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.chat,
        extraOverrides: _overrides(chat, isSubscriber: true),
      );
      expect(find.text('1'), findsNothing);

      chat.controller.debugIncoming(
        conversationId: _community,
        senderId: 'bat',
        text: 'Сайн уу',
      );
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
    });

    test('days read as today, yesterday, then the date', () {
      final now = DateTime(2026, 10, 3, 9);
      expect(dayLabel(DateTime(2026, 10, 3, 1), now), 'Өнөөдөр');
      expect(dayLabel(DateTime(2026, 10, 2, 23), now), 'Өчигдөр');
      expect(dayLabel(DateTime(2026, 9, 18), now), '9-р сарын 18');
    });

    test('a sender keeps one name colour', () {
      expect(senderColor('sarnai'), senderColor('sarnai'));
    });
  });

  group('room menu', () {
    testWidgets('opens a page listing the five room tools', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      for (final label in ['Гишүүд', 'Медиа', 'Хоч нэр', 'Хайх', 'Мэдэгдэл']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('a locked room has no tools to peek through', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: false),
      );

      expect(find.byIcon(Icons.more_horiz), findsNothing);
    });

    testWidgets('notifications can be switched off', (tester) async {
      final chat = _chat();
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(chat, isSubscriber: true),
      );

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(chat.controller.notifications(_community), isTrue);

      // The switch sits in the row itself: no sheet in between.
      await tester.tap(find.text('Мэдэгдэл'));
      await tester.pumpAndSettle();
      expect(chat.controller.notifications(_community), isFalse);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(chat.controller.notifications(_community), isTrue);
    });

    testWidgets('the menu is a page with an unframed avatar on top', (
      tester,
    ) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.byType(PopupMenuButton), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is CommunityAvatar && !w.framed),
        findsOneWidget,
      );
      // The avatar block is 30% of the screen, status bar included.
      expect(
        tester.getSize(find.byKey(const ValueKey('room-hero'))).height,
        closeTo(
          tester.view.physicalSize.height / tester.view.devicePixelRatio * .3,
          .5,
        ),
      );
    });

    testWidgets('a menu row opens its page', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.community(ChatRoutes.chat, _community),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Гишүүд'));
      await tester.pumpAndSettle();

      expect(find.byType(CommunityMembersPage), findsOneWidget);
    });

    testWidgets('a member opens their profile and shows their nickname', (
      tester,
    ) async {
      final chat = _chat();
      chat.controller.setNickname(_community, 'sarnai', 'Сар');
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.members(
          ChatRoutes.community(ChatRoutes.chat, _community),
        ),
        extraOverrides: _overrides(chat, isSubscriber: true),
      );

      expect(find.text('Сар'), findsOneWidget);
      expect(find.text('Сарнай'), findsOneWidget);

      await tester.tap(find.text('Сар'));
      await tester.pumpAndSettle();

      expect(find.byType(ProfilePage), findsOneWidget);
    });

    testWidgets('search finds messages by their words', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.search(
          ChatRoutes.community(ChatRoutes.chat, _community),
        ),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      await tester.enterText(find.byType(TextField), 'БҮЛЭГ');
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Дараагийн', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Fan art', findRichText: true), findsNothing);

      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('Илэрц олдсонгүй'), findsOneWidget);
    });

    testWidgets('media is split into photos and videos', (tester) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.media(
          ChatRoutes.community(ChatRoutes.chat, _community),
        ),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );

      expect(find.byType(AttachmentThumb), findsNWidgets(3));
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);

      await tester.tap(find.text('Видео'));
      await tester.pumpAndSettle();

      expect(find.byType(AttachmentThumb), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });
  });

  // A status the owner picked on their profile must hold in every member list,
  // whatever the connection says. Seed data: 5 of the 8 users are connected.
  group('member status', () {
    ProfileController profiles(WidgetTester tester, Type page) =>
        ProviderScope.containerOf(tester.element(find.byType(page)))
            .read(profileControllerProvider);

    testWidgets(
      'the community roster lists a member by the status they chose',
      (tester) async {
        await pumpDollsApp(
          tester,
          initialLocation: ChatRoutes.members(
            ChatRoutes.community(ChatRoutes.chat, _community),
          ),
          extraOverrides: _overrides(_chat(), isSubscriber: true),
        );
        expect(find.text('Онлайн · 5'), findsOneWidget);
        expect(find.text('Офлайн · 3'), findsOneWidget);

        profiles(tester, CommunityMembersPage)
          ..setPresence(
            userId: 'sarnai',
            presence: ProfilePresence.disconnected,
          )
          ..setPresence(userId: 'bat', presence: ProfilePresence.unknown)
          ..setPresence(userId: 'tuya', presence: ProfilePresence.active);
        await tester.pump();

        expect(find.text('Онлайн · 4'), findsOneWidget);
        expect(find.text('Офлайн · 4'), findsOneWidget);
      },
    );

    testWidgets('a group member\'s online dot follows the status they chose', (
      tester,
    ) async {
      await pumpDollsApp(
        tester,
        initialLocation: ChatRoutes.members(
          ChatRoutes.thread(ChatRoutes.chat, 'fantasy-club'),
        ),
        extraOverrides: _overrides(_chat(), isSubscriber: true),
      );
      bool online(String name) => tester
          .widgetList<UserAvatar>(
            find.descendant(
              of: find.byType(GroupMembersPage),
              matching: find.byType(UserAvatar),
            ),
          )
          .singleWhere((avatar) => avatar.fallbackLabel == name)
          .isOnline;
      expect(online('Сарнай'), isTrue);

      profiles(
        tester,
        GroupMembersPage,
      ).setPresence(userId: 'sarnai', presence: ProfilePresence.disconnected);
      await tester.pump();

      expect(online('Сарнай'), isFalse);
      expect(online('Бат'), isTrue);
    });
  });
}
