import 'dart:async';

import 'package:dollsmanga_mobile_app/core/catalog.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/core/theme/app_theme.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/account_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/bookmarks_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_controller.dart';
import 'package:dollsmanga_mobile_app/features/profile/application/profile_view.dart';
import 'package:dollsmanga_mobile_app/features/profile/data/mock_account_repository.dart';
import 'package:dollsmanga_mobile_app/features/profile/domain/account_profile.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/account_panels.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/account_api_harness.dart';
import '../../helpers/mobile_auth_harness.dart';

void main() {
  late AccountHarness h;
  late AccountController account;
  late BookmarksController bookmarks;
  late ProfileController cosmetics;
  Future<void> drive(WidgetTester tester, Future<void> future) async {
    var complete = false;
    Object? error;
    final waiting = future.then(
      (_) => complete = true,
      onError: (Object e, StackTrace _) {
        error = e;
        complete = true;
      },
    );
    for (var i = 0; i < 100 && !complete; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(complete, isTrue);
    await waiting;
    if (error != null) throw error!;
  }

  // Queues live in the widget test clock, so pumps drive the fake HTTP work.
  Future<void> prepare(WidgetTester tester) async {
    h = AccountHarness();
    await drive(tester, h.start());
    h.bookmarks[AccountHarness.seriesA] = h.bookmark(AccountHarness.seriesA);
    account = AccountController(h.repo)..bind(AuthHarness.accountId);
    bookmarks = BookmarksController(h.repo, h.local)
      ..bind(AuthHarness.accountId);
    cosmetics = ProfileController(h.local);
    await drive(tester, account.load());
    await drive(tester, bookmarks.synchronize());
  }

  tearDown(() {
    account.dispose();
    bookmarks.dispose();
    cosmetics.dispose();
    h.dispose();
  });

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountControllerProvider.overrideWithValue(account),
          bookmarksControllerProvider.overrideWithValue(bookmarks),
          localStateProvider.overrideWithValue(h.local),
          catalogProvider.overrideWithValue(const LocalCatalog()),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> panels(WidgetTester tester, {double scale = 1}) => mount(
    tester,
    const SingleChildScrollView(
      child: Column(
        children: [
          AccountDetailsPanel(ownerId: AuthHarness.accountId),
          AccountBookmarksPanel(ownerId: AuthHarness.accountId),
          AccountHistoryPanel(ownerId: AuthHarness.accountId),
        ],
      ),
    ),
    scale: scale,
  );

  Future<void> openStudio(WidgetTester tester) async {
    final view = ProfileView.resolve(
      userId: AuthHarness.accountId,
      isMe: true,
      accountName: account.data!.identity.name,
      accountBio: 'Private bio',
      accountAvatarPath: 'assets/images/cover_moonlit_heir.png',
      isOnline: true,
      profile: null,
      state: cosmetics.stateFor(AuthHarness.accountId),
    );
    await mount(
      tester,
      Builder(
        builder: (context) => TextButton(
          child: const Text('Open'),
          onPressed: () => showProfileStudio(
            context,
            controller: cosmetics,
            view: view,
            onPickAvatar: () async => null,
            onPickCover: () async => null,
            onCommitDraft: (draft) async {
              await account.rename(draft.name!);
              return draft.copyWith(name: account.data!.identity.name);
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'account panels show server stats, bookmark title and fractional history',
    (tester) async {
      await prepare(tester);
      await panels(tester);
      expect(find.text('Оноо: 123'), findsOneWidget);
      expect(find.text('Байр: 18'), findsOneWidget);
      expect(find.text('Сарны манга'), findsNWidgets(2));
      expect(find.text('Бүлэг 1.5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'age consent cannot apply to an account switched during its dialog',
    (tester) async {
      await prepare(tester);
      await panels(tester);
      await tester.tap(find.byKey(const ValueKey('account-age-switch')));
      await tester.pumpAndSettle();
      account.bind(AuthHarness.otherId);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('account-age-consent')));
      await tester.pumpAndSettle();
      expect(h.calls('user/me/confirm-age'), isEmpty);
    },
  );

  testWidgets('age dialog cancellation does not call confirmation API', (
    tester,
  ) async {
    await prepare(tester);
    await panels(tester);
    await tester.tap(find.byKey(const ValueKey('account-age-switch')));
    await tester.pumpAndSettle();
    expect(h.calls('user/me/confirm-age'), isEmpty);
    await tester.tap(find.text('Болих'));
    await tester.pumpAndSettle();
    expect(h.calls('user/me/confirm-age'), isEmpty);
    expect(account.data!.ageConfirmedAt, isNull);
  });

  testWidgets(
    'age consent reports a null server timestamp without enabling switch',
    (tester) async {
      await prepare(tester);
      h.handler = (r) => r.path == 'user/me/confirm-age'
          ? authReply({'ageConfirmedAt': null})
          : h.respond(r);
      await panels(tester);
      await tester.tap(find.byKey(const ValueKey('account-age-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('account-age-consent')));
      await tester.pumpAndSettle();
      expect(h.calls('user/me/confirm-age'), hasLength(1));
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('account-age-switch')),
            )
            .value,
        isFalse,
      );
      expect(
        find.text(
          'Насны баталгаажуулалт хадгалагдаагүй байна. Дахин оролдоно уу.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('pending bookmark deletion shows retry and restores after sync', (
    tester,
  ) async {
    await prepare(tester);
    h.handler = (_) => authReply({'message': 'Түр холболтгүй'}, status: 503);
    await mount(tester, const AccountBookmarksPanel());
    await tester.tap(find.byTooltip('Хадгалснаас хасах'));
    await tester.pumpAndSettle();
    expect(bookmarks.pendingCount, 1);
    expect(find.text('Синк хүлээгдэж байна: 1'), findsOneWidget);
    expect(find.text('Дахин синк хийх'), findsOneWidget);
    h.handler = null;
    await tester.tap(find.text('Дахин синк хийх'));
    await tester.pumpAndSettle();
    expect(bookmarks.pendingCount, 0);
    expect(h.bookmarks, isEmpty);
    expect(find.text('Хадгалсан манга алга.'), findsOneWidget);
  });

  testWidgets(
    'panels owned by the previous account hide after account switch',
    (tester) async {
      await prepare(tester);
      await panels(tester);
      account.bind(AuthHarness.otherId);
      bookmarks.bind(AuthHarness.otherId);
      account.data = const AccountProfile(
        identity: AccountIdentity(id: AuthHarness.otherId, name: 'Private B'),
        points: 999,
      );
      await tester.pumpAndSettle();
      expect(find.text('Оноо: 999'), findsNothing);
      expect(find.text('Бүртгэлийн мэдээлэл'), findsNothing);
      expect(find.text('Хадгалсан манга'), findsNothing);
      expect(find.text('Сүүлд уншсан'), findsNothing);
    },
  );

  testWidgets(
    'mock account is clearly labelled and survives large text on a narrow phone',
    (tester) async {
      await prepare(tester);
      account.dispose();
      account = AccountController(
        MockAccountRepository(
          identity: () =>
              const AccountIdentity(id: AuthHarness.accountId, name: 'Жишээ'),
          local: h.local,
        ),
      )..bind(AuthHarness.accountId);
      await account.load();
      await panels(tester, scale: 2);
      expect(
        find.text('Жишээ өгөгдөл · өөрчлөлтүүд серверт илгээгдэхгүй.'),
        findsOneWidget,
      );
      expect(find.text('Оноо: 120'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('studio cancellation leaves API and local identity unchanged', (
    tester,
  ) async {
    await prepare(tester);
    await openStudio(tester);
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'Хадгалаагүй нэр',
    );
    await tester.tap(find.byKey(const ValueKey('profile-sheet-close-button')));
    await tester.pumpAndSettle();
    expect(h.calls('user/me', method: 'PATCH'), isEmpty);
    expect(account.data!.identity.name, 'Уншигч');
    expect(cosmetics.stateFor(AuthHarness.accountId).name, isNull);
  });

  testWidgets(
    'studio waits for name acknowledgement and commits local cosmetics afterwards',
    (tester) async {
      await prepare(tester);
      final entered = Completer<void>(), release = Completer<void>();
      h.handler = (r) async {
        if (r.path == 'user/me' && r.method == 'PATCH') {
          entered.complete();
          await release.future;
        }
        return h.respond(r);
      };
      await openStudio(tester);
      await tester.enterText(
        find.byKey(const ValueKey('profile-edit-name')),
        'Баталсан нэр',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
      await tester.pump();
      await drive(tester, entered.future);
      expect(find.byType(ProfileStudio), findsOneWidget);
      expect(cosmetics.stateFor(AuthHarness.accountId).name, isNull);
      release.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileStudio), findsNothing);
      expect(account.data!.identity.name, 'Баталсан нэр');
      expect(cosmetics.stateFor(AuthHarness.accountId).name, 'Баталсан нэр');
      expect(h.calls('user/me', method: 'PATCH').single.data, {
        'name': 'Баталсан нэр',
      });
    },
  );

  testWidgets('failed studio save stays open with its editable draft', (
    tester,
  ) async {
    await prepare(tester);
    h.handler = (_) => authReply({'message': 'Энэ нэр боломжгүй'}, status: 400);
    await openStudio(tester);
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'Шинэ нэр',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('profile-studio-apply')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileStudio), findsOneWidget);
    expect(find.text('Энэ нэр боломжгүй'), findsOneWidget);
    expect(account.data!.identity.name, 'Уншигч');
    expect(cosmetics.stateFor(AuthHarness.accountId).name, isNull);
  });

  testWidgets('studio hides its old private draft after signout', (
    tester,
  ) async {
    await prepare(tester);
    await openStudio(tester);
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'Хувийн ноорог',
    );
    account.bind(null);
    await tester.pumpAndSettle();
    expect(find.text('Хувийн ноорог'), findsNothing);
    expect(find.byKey(const ValueKey('profile-edit-name')), findsNothing);
    expect(
      find.text('Нэвтрэх төлөв өөрчлөгдсөн. Профайлаа дахин нээнэ үү.'),
      findsOneWidget,
    );
    expect(h.calls('user/me', method: 'PATCH'), isEmpty);
  });
}
