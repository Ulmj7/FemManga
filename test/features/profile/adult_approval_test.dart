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
      verification: null,
    ));
    expect(await fetchReadingAccess(dio), (
      until: null,
      daysLeft: null,
      adult: false,
      verification: null,
    ));
    expect((await fetchReadingAccess(dio))?.adult, isFalse);
    expect(await fetchReadingAccess(dio), isNull);
  });

  test('a dropped connection keeps the last 18+ answer and pass', () async {
    replies = [
      (until: null, daysLeft: null, adult: false, verification: null),
      (until: until, daysLeft: 70, adult: true, verification: null),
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
      (until: null, daysLeft: null, adult: false, verification: null),
      (until: null, daysLeft: null, adult: false, verification: null),
      (until: null, daysLeft: null, adult: true, verification: null),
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
      replies = [
        (until: null, daysLeft: null, adult: approved, verification: null),
      ];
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
      // An unknown status (older server or failed read) still lets the
      // reader ask; approved readers have nothing to ask for.
      expect(
        find.byKey(const ValueKey('account-request-adult')),
        approved ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('reader can still ask when the status could not be read', (
    tester,
  ) async {
    var posts = 0;
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        if (request.method == 'POST') {
          posts++;
          return authReply({
            'status': 'none',
            'adult': false,
            'adultVerification': 'pending',
          });
        }
        return authReply({'detail': 'unavailable'}, status: 503);
      });
    addTearDown(dio.close);
    final account = AccountController(
      LocalAccountRepository(
        identity: () => const AccountIdentity(id: 'reader', name: 'Saraa'),
        readingAccess: () => fetchReadingAccess(dio),
        submitAdultVerification: () => submitAdultVerification(dio),
      ),
    )..bind('reader');
    addTearDown(account.dispose);
    await tester.runAsync(account.load);
    expect(account.data?.adultVerification, isNull);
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
    final button = find.byKey(const ValueKey('account-request-adult'));
    expect(button, findsOneWidget);
    expect(find.text('18+ эрх хүсэх'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-send-adult-request')));
    await tester.pumpAndSettle();
    expect(posts, 1);
    expect(find.text('Хүсэлтийг админ хянаж байна.'), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets('reader submits a request and sees when it is declined', (
    tester,
  ) async {
    var status = 'none';
    final dio = Dio(BaseOptions(baseUrl: 'http://example.test/api/'))
      ..httpClientAdapter = AuthAdapter((request) {
        if (request.method == 'POST') {
          expect(request.path, 'user/adult-verification');
          status = 'pending';
        } else {
          expect(request.path, 'user/reading-access');
        }
        return authReply({
          'status': 'none',
          'adult': false,
          'adultVerification': status,
        });
      });
    addTearDown(dio.close);
    final account = AccountController(
      LocalAccountRepository(
        identity: () => const AccountIdentity(id: 'reader', name: 'Saraa'),
        readingAccess: () => fetchReadingAccess(dio),
        submitAdultVerification: () => submitAdultVerification(dio),
      ),
    )..bind('reader');
    addTearDown(account.dispose);
    await tester.runAsync(account.load);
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
    final button = find.byKey(const ValueKey('account-request-adult'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-send-adult-request')));
    await tester.pumpAndSettle();
    expect(status, 'pending');
    expect(find.text('Хүсэлтийг админ хянаж байна.'), findsOneWidget);
    expect(button, findsNothing);
    expect(account.data?.adultApproved, isFalse);

    status = 'declined';
    await tester.runAsync(account.load);
    await tester.pumpAndSettle();
    expect(find.text('Админ хүсэлтээс татгалзсан.'), findsOneWidget);
    expect(find.text('Дахин хүсэлт илгээх'), findsOneWidget);
  });
}
