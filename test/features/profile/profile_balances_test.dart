import 'dart:math';

import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_cosmetic.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/profile_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/user_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/frame/profile_balances.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_page.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_dolls_app.dart';

const _coins = ValueKey('profile-coin-balance');

class _Profiles implements ProfileRepository {
  const _Profiles();

  @override
  UserProfile? findProfile(String userId) => UserProfile(
    userId: userId,
    stats: const ProfileStats(reading: 0, favorites: 0, followers: 0),
    coins: 2500,
  );

  @override
  List<ProfileCosmetic> cosmetics() => const [];
}

Future<void> _openProfile(WidgetTester tester, String userId) => pumpDollsApp(
  tester,
  initialLocation: ProfileRoutes.location(HomeRoutes.home, userId),
  extraOverrides: [
    chatRepositoryProvider.overrideWithValue(MockChatRepository()),
    profileRepositoryProvider.overrideWithValue(const _Profiles()),
  ],
);

void main() {
  testWidgets('the balance sits beneath the name and drops when you buy', (
    tester,
  ) async {
    await _openProfile(tester, 'you');

    expect(find.text('2,500'), findsOneWidget);
    final name = tester.getRect(find.byKey(const ValueKey('profile-name-row')));
    final coin = tester.getRect(find.byKey(_coins));
    final button = tester.getRect(
      find.byKey(const ValueKey('profile-studio-button')),
    );
    expect(coin.top, greaterThan(name.bottom));
    expect(button.top, greaterThan(coin.bottom));
    // The balance lines up with the button without taking a card's height.
    expect((coin.left, coin.width), (button.left, button.width));
    expect(coin.height, lessThanOrEqualTo(40));

    final controller = ProviderScope.containerOf(
      tester.element(find.byType(ProfilePage)),
    ).read(profileControllerProvider);
    controller.purchaseAndEquip(
      userId: 'you',
      initialCoins: 2500,
      cosmetic: const ProfileCosmetic(
        id: 'frame.test',
        type: ProfileCosmeticType.profileFrame,
        name: 'Test frame',
        description: '',
        price: 100,
      ),
    );
    await tester.pump();
    expect(find.text('2,400'), findsOneWidget);
    expect(find.text('2,500'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('someone else\'s profile never shows their balance', (
    tester,
  ) async {
    await _openProfile(tester, 'sarnai');

    // The profile itself is up, so the absence below is not a failed load.
    expect(find.byKey(const ValueKey('profile-name-row')), findsOneWidget);
    expect(find.byKey(_coins), findsNothing);
    expect(find.byKey(const ValueKey('profile-sign-out')), findsNothing);
    expect(find.text('2,500'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(375, 812), const Size(812, 375)]) {
    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('the balance fits at $size with ${scale}x text', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(38, 16, 16, 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 360,
                      child: ProfileBalances(coins: 1280),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        // Fills the row (minus the padding above), up to the 360 cap.
        expect(
          tester.getSize(find.byKey(_coins)).width,
          min(360, size.width - 38 - 16),
        );
        expect(find.text('1,280'), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(_coins)),
          matchesSemantics(label: 'COIN, 1,280.'),
        );
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }

  testWidgets('zero and large balances keep exact amounts readable', (
    tester,
  ) async {
    for (final (coins, text) in [(0, '0'), (123456789, '123,456,789')]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 240, child: ProfileBalances(coins: coins)),
          ),
        ),
      );
      expect(find.text(text), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a large balance wraps without clipping at maximum text size', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: const Scaffold(
            body: SizedBox(
              width: 240,
              child: ProfileBalances(coins: 123456789),
            ),
          ),
        ),
      ),
    );
    final balance = tester.getRect(find.byKey(_coins));
    final amount = tester.getRect(find.text('123,456,789'));
    expect(amount.left, greaterThanOrEqualTo(balance.left));
    expect(amount.right, lessThanOrEqualTo(balance.right));
    expect(amount.bottom, lessThanOrEqualTo(balance.bottom));
    expect(tester.takeException(), isNull);
  });
}
