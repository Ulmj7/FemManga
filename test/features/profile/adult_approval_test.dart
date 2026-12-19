import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/account_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/local_account_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/reading_access_api.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/account_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/account_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mobile_auth_harness.dart';

/// On the Novelle server Admin decides who is an adult, so the profile shows
/// that decision instead of a switch readers could flip themselves.
void main() {
  final until = DateTime.utc(2027, 2, 28);
  late List<ReadingAccess?> replies;
  LocalAccountRepository repository() => LocalAccountRepository(
    identity: () => const AccountIdentity(id: 'reader', name: 'Saraa'),
    readingAccess: () async => replies.removeAt(0),
  );

  test('the server answer carries the pass and 18+ approval', () async {
    final answers = <Object?>[
      {
        'status': 'active',
        'until': '2027-02-28',
        'daysLeft': 70,
        'adult': true,
      },
      {'status': 'none', 'until': null, 'daysLeft': null, 'adult': false},
      // Older servers do not send the field, which means nobody is approved.
      {'status': 'none', 'until': null, 'daysLeft': null},
      'not an object',
    ];
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((_) => authReply(answers.removeAt(0)));
    addTearDown(dio.close);
    expect(await fetchReadingAccess(dio), (
      until: DateTime.parse('2027-02-28'),
      daysLeft: 70,
      adult: true,
    ));
    expect(await fetchReadingAccess(dio), (
      until: null,
      daysLeft: null,
      adult: false,
    ));
    expect((await fetchReadingAccess(dio))?.adult, isFalse);
    expect(await fetchReadingAccess(dio), isNull);
  });

  test('a dropped connection keeps the last 18+ answer and pass', () async {
    replies = [
      (until: null, daysLeft: null, adult: false),
      (until: until, daysLeft: 70, adult: true),
      null,
    ];
    final repo = repository();
    final first = await repo.fetchProfile();
    expect((first.adultApproved, first.premiumUntil), (false, null));
    final approved = await repo.fetchProfile();
    expect((approved.adultApproved, approved.premiumUntil), (true, until));
    final offline = await repo.fetchProfile();
    expect((offline.adultApproved, offline.premiumUntil), (true, until));
  });

  test('servers where readers confirm their own age leave it unset', () async {
    final repo = LocalAccountRepository(
      identity: () => const AccountIdentity(id: 'reader', name: 'Saraa'),
    );
    expect((await repo.fetchProfile()).adultApproved, isNull);
  });

  test('a changed approval asks for the titles to be reloaded', () async {
    replies = [
      (until: null, daysLeft: null, adult: false),
      (until: null, daysLeft: null, adult: false),
      (until: null, daysLeft: null, adult: true),
    ];
    var reloads = 0;
    final account = AccountController(
      repository(),
      onAccessChanged: () => reloads++,
    )..bind('reader');
    addTearDown(account.dispose);
    await account.load();
    await account.load();
    expect(reloads, 0);
    await account.load();
    expect(reloads, 1);
    expect(account.data!.adultApproved, isTrue);
  });

  for (final approved in [false, true]) {
    testWidgets('profile shows Admin\'s answer ($approved) without a switch', (
      tester,
    ) async {
      replies = [(until: null, daysLeft: null, adult: approved)];
      final account = AccountController(repository())..bind('reader');
      addTearDown(account.dispose);
      await account.load();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [accountControllerProvider.overrideWithValue(account)],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: AccountDetailsPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('account-adult-status')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('account-age-switch')), findsNothing);
      expect(
        find.text(
          approved
              ? 'Насанд хүрсэн гэж админ баталгаажуулсан.'
              : 'Админ баталгаажуулаагүй тул харагдахгүй.',
        ),
        findsOneWidget,
      );
    });
  }
}
