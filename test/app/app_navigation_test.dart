import 'package:dollsmanga_mobile_app/app/catalog/manga_catalog_bridge.dart';
import 'package:dollsmanga_mobile_app/app/app_modules.dart';
import 'package:dollsmanga_mobile_app/app/dolls_app.dart';
import 'package:dollsmanga_mobile_app/app/shell/app_shell.dart';
import 'package:dollsmanga_mobile_app/core/app_theme.dart';
import 'package:dollsmanga_mobile_app/core/widgets/app_svg_icon.dart';
import 'package:dollsmanga_mobile_app/features/calendar/calendar_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/home_screen.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/home_poster_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/weekly_top_manga_overlay.dart';
import 'package:dollsmanga_mobile_app/features/home/data/mock_ranking.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/sections/ranking_section.dart';
import 'package:dollsmanga_mobile_app/features/home/presentation/edge_compressing_carousel.dart';
import 'package:dollsmanga_mobile_app/core/router/active_tab.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_routes.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_module.dart';
import 'package:dollsmanga_mobile_app/features/auth/auth_session.dart';
import 'package:dollsmanga_mobile_app/features/auth/forgot_password/forgot_password_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/register/register_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/login/login_page.dart';
import 'package:dollsmanga_mobile_app/features/auth/reset_password/reset_password_page.dart';
import 'package:dollsmanga_mobile_app/features/chat/data/mock_chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/chat/domain/chat_repository.dart';
import 'package:dollsmanga_mobile_app/features/home/home_routes.dart';
import 'package:dollsmanga_mobile_app/features/rank/rank_routes.dart';
import 'package:dollsmanga_mobile_app/features/rank/rank_screen.dart';
import 'package:dollsmanga_mobile_app/features/manga/data/mock_manga_repository.dart';
import 'package:dollsmanga_mobile_app/features/manga/manga_routes.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_screen.dart';
import 'package:dollsmanga_mobile_app/features/manga_detail/manga_detail_routes.dart';
import 'package:dollsmanga_mobile_app/features/profile/presentation/profile_page.dart';
import 'package:dollsmanga_mobile_app/features/profile/profile_routes.dart';
import 'package:dollsmanga_mobile_app/features/reels/reels_routes.dart';
import 'package:dollsmanga_mobile_app/features/settings/settings_routes.dart';
import 'package:dollsmanga_mobile_app/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/pump_dolls_app.dart';

void _homeCalendarAndRankingTests() {
  final catalog = catalogFromManga(MockMangaRepository.items);
  for (final entry in [
    ('Сүүлд орсон бүлэг', CalendarSection.latestChapters, 15),
    ('Дууссан', CalendarSection.completed, 4),
  ]) {
    testWidgets('${entry.$1} More selects Calendar and preserves Home scroll', (
      tester,
    ) async {
      await pumpDollsApp(tester, catalog: catalog);
      final section = find.byWidgetPredicate(
        (widget) => widget is HomePosterSection && widget.title == entry.$1,
      );
      await Scrollable.ensureVisible(tester.element(section), alignment: .3);
      await tester.pumpAndSettle();
      final homeScroll = tester
          .widget<CustomScrollView>(
            find.byKey(const PageStorageKey('home-scroll')),
          )
          .controller!;
      final before = homeScroll.offset;
      await tester.tap(
        find.descendant(of: section, matching: find.text('Бүгдийг үзэх')),
      );
      await tester.pumpAndSettle();
      final calendar = find.byType(CalendarScreen);
      expect(tester.widget<CalendarScreen>(calendar).section, entry.$2);
      final shell = tester.widget<AppShell>(find.byType(AppShell));
      expect(shell.shell.currentIndex, 1);
      final router = GoRouter.of(tester.element(calendar));
      expect(router.routeInformationProvider.value.uri.path, '/calendar');
      expect(
        router.routeInformationProvider.value.uri.queryParameters['section'],
        entry.$2.name,
      );
      expect(
        tester
            .widget<SliverGrid>(find.byKey(const ValueKey('manhwa-grid')))
            .delegate
            .estimatedChildCount,
        entry.$3,
      );
      expect(find.byKey(const ValueKey('manga-list-empty-page')), findsNothing);
      await tester.tap(find.byTooltip('Нүүр'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(
        tester.widget<AppShell>(find.byType(AppShell)).shell.currentIndex,
        0,
      );
      expect(homeScroll.offset, closeTo(before, .1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final ranked in MockRanking.week.take(5).indexed) {
    testWidgets('restored weekly cover ${ranked.$1 + 1} opens its own Detail', (
      tester,
    ) async {
      await pumpDollsApp(tester, catalog: catalog);
      final ranking = find.byType(RankingSection);
      await tester.ensureVisible(ranking);
      await tester.pumpAndSettle();
      final carousel = tester.widget<EdgeCompressingCarousel>(
        find.descendant(
          of: ranking,
          matching: find.byType(EdgeCompressingCarousel),
        ),
      );
      expect(carousel.itemCount, 5);
      final row = tester
          .widget<ListView>(
            find.byKey(const PageStorageKey('home-weekly-top-five')),
          )
          .controller!;
      row.jumpTo(
        (ranked.$1 * (carousel.itemWidth + carousel.itemSpacing)).clamp(
          0.0,
          row.position.maxScrollExtent,
        ),
      );
      await tester.pumpAndSettle();
      final entry = ranked.$2;
      final title = find.descendant(
        of: ranking,
        matching: find.text(entry.title),
      );
      final card = find
          .ancestor(of: title, matching: find.byType(InkWell))
          .first;
      final cover = find.descendant(of: card, matching: find.byType(Image));
      expect(
        (tester.widget<Image>(cover).image as AssetImage).assetName,
        entry.coverPath,
      );
      await tester.tap(cover);
      await tester.pumpAndSettle();
      final detail = tester.widget<MangaDetailScreen>(
        find.byType(MangaDetailScreen),
      );
      expect(detail.id, entry.id);
      expect(catalog.find(detail.id)!.title, entry.title);
      expect(catalog.find(detail.id)!.cover!.location, entry.coverPath);
      expect(tester.takeException(), isNull);
    });
  }

  for (var index = 0; index < 3; index++) {
    testWidgets('weekly intro uses restored manga ${index + 1}', (
      tester,
    ) async {
      await pumpDollsApp(tester, catalog: catalog, settle: false);
      await tester.pumpAndSettle();
      final overlay = tester.widget<WeeklyTopMangaOverlay>(
        find.byType(WeeklyTopMangaOverlay),
      );
      expect(overlay.items, hasLength(3));
      expect(
        overlay.items.map((item) => item.id),
        MockRanking.week.take(3).map((item) => item.id),
      );
      for (var step = 0; step < index; step++) {
        await tester.drag(
          find.byKey(const ValueKey('weekly-top-front-card')),
          const Offset(-100, 0),
        );
        await tester.pumpAndSettle();
      }
      final entry = MockRanking.week[index];
      final front = find.byKey(const ValueKey('weekly-top-front-card'));
      final cover = tester.widget<Image>(
        find.descendant(of: front, matching: find.byType(Image)),
      );
      expect((cover.image as AssetImage).assetName, entry.coverPath);
      await tester.tap(front);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MangaDetailScreen>(find.byType(MangaDetailScreen)).id,
        entry.id,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

void main() {
  testWidgets('a profile can open before the home notes finish layout', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      initialLocation: ProfileRoutes.location(HomeRoutes.home, 'you'),
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(MockChatRepository()),
      ],
    );
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  _homeCalendarAndRankingTests();
  final catalog = catalogFromManga(MockMangaRepository.items);

  testWidgets('reel blends its tab bar and home restores the glass surface', (
    tester,
  ) async {
    await pumpDollsApp(tester, initialLocation: ReelsRoutes.reels);
    final surface = tester.widget<Material>(
      find.byKey(const ValueKey('tab-blended-surface')),
    );
    expect(surface.color, AppColors.reelBackground);
    expect(surface.elevation, 0);
    expect(surface.borderRadius, BorderRadius.circular(32));
    expect(surface.shape, isNull);
    expect(find.byKey(const ValueKey('tab-glass-highlight')), findsNothing);
    final bar = find.byKey(const ValueKey('floating-tab-bar'));
    expect(
      find.descendant(of: bar, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final reelBarSize = tester.getSize(bar);
    final reelBarPosition = tester.getTopLeft(bar);
    final selection = tester.widget<AnimatedPositioned>(
      find.descendant(of: bar, matching: find.byType(AnimatedPositioned)),
    );
    expect(
      ((selection.child as DecoratedBox).decoration as BoxDecoration).color,
      Colors.white.withValues(alpha: .08),
    );
    final reelLabel = find.descendant(
      of: find.byKey(const ValueKey('floating-tab-bar')),
      matching: find.text('Reel'),
    );
    expect(reelLabel, findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('floating-tab-bar'))).height,
      64,
    );
    expect(find.byTooltip('Reel'), findsOneWidget);
    for (final entry in {'Reel': 1.0, 'Нүүр': .6}.entries) {
      final filter = tester.widget<ColorFiltered>(
        find
            .descendant(
              of: find.byTooltip(entry.key),
              matching: find.byType(ColorFiltered),
            )
            .first,
      );
      expect(
        filter.colorFilter,
        ColorFilter.mode(
          Colors.white.withValues(alpha: entry.value),
          BlendMode.srcIn,
        ),
      );
    }
    expect(
      tester
          .widget<IconTheme>(
            find
                .descendant(
                  of: find.byTooltip('Reel'),
                  matching: find.byType(IconTheme),
                )
                .first,
          )
          .data
          .color,
      Colors.white,
    );
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.byTooltip('Reel'),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
    await tester.tap(find.byTooltip('Нүүр'));
    await tester.pumpAndSettle();
    final homeSurface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('tab-glass-surface')),
    );
    final homeDecoration = homeSurface.decoration as BoxDecoration;
    expect(homeDecoration.color, AppColors.surface.withValues(alpha: .62));
    expect(homeDecoration.border, Border.all(color: const Color(0x1FFFFFFF)));
    expect(homeDecoration.borderRadius, BorderRadius.circular(32));
    expect(find.byKey(const ValueKey('tab-blended-surface')), findsNothing);
    expect(find.byKey(const ValueKey('tab-glass-highlight')), findsOneWidget);
    expect(tester.getSize(bar).height, 64);
    expect(tester.getSize(bar), reelBarSize);
    expect(tester.getTopLeft(bar), reelBarPosition);
    await tester.tap(find.byTooltip('Reel'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab-blended-surface')), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-glass-highlight')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('five tabs place Rank after Reel without add action', (
    tester,
  ) async {
    await pumpDollsApp(tester, catalog: catalog);
    final labels = ['Нүүр', 'Календарь', 'Reel', 'Rank', 'Чат'];
    final positions = [
      for (final label in labels) tester.getCenter(find.byTooltip(label)).dx,
    ];
    expect(positions, orderedEquals([...positions]..sort()));
    expect(
      tester.getSize(find.byKey(const ValueKey('floating-tab-bar'))).height,
      64,
    );
    expect(find.byTooltip('Нэмэх'), findsNothing);
    expect(
      find.descendant(
        of: find.byTooltip('Rank'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppSvgIcon &&
              widget.asset == AppIconAssets.rankingOutline,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Rank'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byTooltip('Rank'),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AppSvgIcon &&
              widget.asset == AppIconAssets.rankingFilled,
        ),
      ),
      findsOneWidget,
    );
    expect(find.byType(RankScreen), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(RankScreen)))
          .routeInformationProvider
          .value
          .uri
          .path,
      RankRoutes.ranking,
    );
    expect(find.byKey(const ValueKey('floating-tab-bar')), findsOneWidget);
  });

  testWidgets('settings module is registered outside the five tabs', (
    tester,
  ) async {
    await pumpDollsApp(tester, initialLocation: SettingsRoutes.settings);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Шинэ бүлэг'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (location, button) in [
    (ProfileRoutes.location(HomeRoutes.home, 'you'), 'profile-sign-out'),
    (SettingsRoutes.settings, 'settings-sign-out'),
  ]) {
    testWidgets(
      '$button exits the account and keeps auth navigation available',
      (tester) async {
        await pumpDollsApp(
          tester,
          initialLocation: location,
          extraOverrides: [
            chatRepositoryProvider.overrideWithValue(MockChatRepository()),
          ],
        );
        final logout = find.byKey(ValueKey(button));
        await tester.ensureVisible(logout);
        await tester.pumpAndSettle();
        expect(tester.getSize(logout).height, greaterThanOrEqualTo(48));
        final context = tester.element(logout);
        final router = GoRouter.of(context);
        final store = ProviderScope.containerOf(context)
            .read(localStateProvider);
        store.setFeature('wallet-test', {'coins': 2500});

        await tester.tap(logout);
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(router.canPop(), isFalse);
        expect(AuthSession(store).signedOut, isTrue);
        expect(store.feature('wallet-test')['coins'], 2500);

        // Back and a private deep link cannot reopen the previous account.
        expect(find.byTooltip('Буцах'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        router.go(ProfileRoutes.location(HomeRoutes.home, 'you'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.byType(ProfilePage), findsNothing);

        final signup = find.widgetWithText(TextButton, 'Шинээр бүртгүүлэх');
        await tester.ensureVisible(signup);
        await tester.tap(signup);
        await tester.pumpAndSettle();
        expect(find.byType(RegisterPage), findsOneWidget);
        await tester.tap(find.byTooltip('Буцах'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Нууц үгээ мартсан?'));
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordPage), findsOneWidget);
        expect(tester.takeException(), isNull);

        // A new app instance still opens authentication after logout.
        await store.flush();
        final restored = LocalState(store.storage);
        await restored.restore();
        expect(AuthSession(restored).signedOut, isTrue);
        expect(restored.feature('wallet-test')['coins'], 2500);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [localStateProvider.overrideWithValue(restored)],
            child: const DollsApp(initialLocation: HomeRoutes.home),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('only a successful login restores access after logout', (
    tester,
  ) async {
    var succeeds = false;
    await pumpDollsApp(
      tester,
      initialLocation: SettingsRoutes.settings,
      modules: AppModules(
        auth: AuthModule(
          onLogin: (_, _) async {
            if (!succeeds) throw StateError('Login rejected');
          },
        ),
      ),
    );
    final logout = find.byKey(const ValueKey('settings-sign-out'));
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    final store = ProviderScope.containerOf(tester.element(logout))
        .read(localStateProvider);
    await tester.tap(logout);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'name@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'Aa1!aaaa');
    final submit = find.widgetWithText(ElevatedButton, 'Нэвтрэх');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(AuthSession(store).signedOut, isTrue);
    expect(find.byType(LoginPage), findsOneWidget);

    succeeds = true;
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(AuthSession(store).signedOut, isFalse);
    expect(find.byType(LoginPage), findsNothing);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reels detail route resolves the same catalog manga', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation: MangaDetailRoutes.location(
        ReelsRoutes.reels,
        'moonlit-heir',
      ),
    );
    final detail = tester.widget<MangaDetailScreen>(
      find.byType(MangaDetailScreen),
    );
    expect(detail.id, 'moonlit-heir');
    expect(tester.takeException(), isNull);
  });

  testWidgets('theater and home rows show mock manga', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpDollsApp(tester, catalog: catalog);

    expect(find.byKey(const ValueKey('theater-stage')), findsOneWidget);
    expect(find.text('Сүүлд орсон бүлэг'), findsOneWidget);
    expect(find.text('Долоо хоногийн шилдэг 5 манга'), findsOneWidget);
    final latest = tester.widget<HomePosterSection>(
      find.byWidgetPredicate(
        (widget) =>
            widget is HomePosterSection && widget.title == 'Сүүлд орсон бүлэг',
      ),
    );
    expect(
      latest.items.map((item) => item.title),
      contains('Мартагдсан хээр тал'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'search and detail hide tabs, then back restores search and home',
    (tester) async {
      await pumpDollsApp(tester, catalog: catalog);
      expect(find.byKey(const ValueKey('floating-tab-bar')), findsOneWidget);
      await tester.tap(find.byTooltip('Хайх'));
      await tester.pumpAndSettle();
      expect(find.text('Манга сонирхох'), findsOneWidget);
      expect(
        find.text('${MockMangaRepository.items.length} манга'),
        findsOneWidget,
      );
      expect(find.byTooltip('Шүүх'), findsNothing);
      expect(find.byKey(const ValueKey('floating-tab-bar')), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.enterText(find.byType(TextField), 'Гүнтний хүүхэд');
      await tester.pump();
      expect(find.text('1 манга'), findsOneWidget);
      await tester.tap(find.text('Гүнтний хүүхэд хэрэгтэй'));
      await tester.pumpAndSettle();

      final detail = find.byType(MangaDetailScreen);
      expect(detail, findsOneWidget);
      expect(
        find.descendant(
          of: detail,
          matching: find.text('Гүнтний хүүхэд хэрэгтэй'),
        ),
        findsWidgets,
      );
      expect(find.byTooltip('Нүүр'), findsNothing);
      expect(find.byKey(const ValueKey('floating-tab-bar')), findsNothing);
      final router = GoRouter.of(tester.element(detail));
      router.pop();
      await tester.pumpAndSettle();

      expect(find.byType(MangaDetailScreen), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Гүнтний хүүхэд',
      );
      expect(find.text('1 манга'), findsOneWidget);
      expect(find.byKey(const ValueKey('floating-tab-bar')), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.byTooltip('Буцах'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Хайх'), findsOneWidget);
      expect(find.byKey(const ValueKey('floating-tab-bar')), findsOneWidget);
      for (final label in ['Нүүр', 'Календарь', 'Reel', 'Rank', 'Чат']) {
        expect(find.byTooltip(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('direct search entry has no tabs and back falls back to home', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation: MangaRoutes.catalog,
    );
    expect(find.text('Манга сонирхох'), findsOneWidget);
    expect(
      find.text('${MockMangaRepository.items.length} манга'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('floating-tab-bar')), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.byTooltip('Буцах'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Хайх'), findsOneWidget);
    expect(find.byKey(const ValueKey('floating-tab-bar')), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byTooltip('Хайх')))
          .routeInformationProvider
          .value
          .uri
          .path,
      HomeRoutes.home,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('search keeps query, genre, list view and scroll after detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpDollsApp(tester, catalog: catalog);
    await tester.tap(find.byTooltip('Хайх'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('catalog-search-field')),
      'т',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    final fantasy = find.byKey(const ValueKey('catalog-genre-fantasy'));
    await tester.ensureVisible(fantasy);
    await tester.tap(fantasy);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalog-view-toggle')));
    await tester.pumpAndSettle();
    final results = find.byKey(const ValueKey('catalog-results-scroll'));
    final scrollable = find.descendant(
      of: results,
      matching: find.byType(Scrollable),
    );
    await tester.drag(results, const Offset(0, -400));
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset, greaterThan(0));
    final router = GoRouter.of(tester.element(results));
    router.push(MangaDetailRoutes.location(HomeRoutes.home, 'moonlit-heir'));
    await tester.pumpAndSettle();
    expect(find.byType(MangaDetailScreen), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'т',
    );
    expect(
      tester
          .widget<Semantics>(
            find.ancestor(of: fantasy, matching: find.byType(Semantics)).first,
          )
          .properties
          .selected,
      isTrue,
    );
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      closeTo(offset, .01),
    );
    expect(find.byType(SliverGrid), findsNothing);
    expect(find.byType(SliverList), findsWidgets);
    await tester.drag(results, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Торлон харах'), findsOneWidget);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('floating-tab-bar')), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile button opens the current user profile', (tester) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(MockChatRepository()),
      ],
    );
    await tester.tap(find.byTooltip('Миний бүртгэл'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePage), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('profile-avatar-upload')), findsNothing);
    expect(find.text('Дагагч'), findsNothing);
    expect(find.text('Дуртай'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('profile-presence-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Холбогдоогүй'));
    await tester.pumpAndSettle();
    Color presenceColor() {
      final dot = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('profile-presence-dot')),
          matching: find.byType(Container),
        ),
      );
      return (dot.decoration! as BoxDecoration).color!;
    }

    expect(presenceColor(), const Color(0xFFE5484D));
    await tester.tap(find.byKey(const ValueKey('profile-presence-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тодорхойгүй'));
    await tester.pumpAndSettle();
    expect(presenceColor(), const Color(0xFF475569));
    final avatar = tester.getRect(
      find.byKey(const ValueKey('profile-avatar-decoration')),
    );
    final name = tester.getRect(find.byKey(const ValueKey('profile-name-row')));
    final edit = tester.getRect(
      find.byKey(const ValueKey('profile-studio-button')),
    );
    expect(name.top, greaterThan(avatar.bottom));
    expect(edit.top, greaterThan(name.bottom));
    await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
    await tester.pumpAndSettle();
    expect(find.text('Профайл студио'), findsOneWidget);
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-avatar-upload')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('profile-cover-upload')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-cover-upload')), findsOneWidget);
  });

  testWidgets('profile edits name, nickname and bio', (tester) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      extraOverrides: [
        chatRepositoryProvider.overrideWithValue(MockChatRepository()),
      ],
    );
    await tester.tap(find.byTooltip('Миний бүртгэл'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-studio-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Мэдээлэл'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-name')),
      'Шинэ нэр',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-nickname')),
      'Од',
    );
    await tester.enterText(
      find.byKey(const ValueKey('profile-edit-bio')),
      'Миний шинэ танилцуулга',
    );
    await tester.ensureVisible(find.text('Хадгалах'));
    await tester.tap(find.text('Хадгалах'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Шинэ нэр'), findsOneWidget);
    expect(find.textContaining('@Од'), findsOneWidget);
    expect(find.text('Миний шинэ танилцуулга'), findsOneWidget);
  });

  testWidgets('auth back buttons return to the homepage', (tester) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation: AuthRoutes.login,
    );
    await tester.ensureVisible(
      find.widgetWithText(TextButton, 'Шинээр бүртгүүлэх'),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Шинээр бүртгүүлэх'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Буцах'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Буцах'));
    await tester.tap(find.byTooltip('Буцах'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsNothing);
    expect(find.byTooltip('Хайх'), findsOneWidget);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
  });

  testWidgets('login opened without history goes back to the homepage', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation: AuthRoutes.login,
    );
    expect(find.byTooltip('Нүүр'), findsNothing);

    await tester.tap(find.byTooltip('Буцах'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Хайх'), findsOneWidget);
    expect(find.byTooltip('Нүүр'), findsOneWidget);
  });

  testWidgets('shell publishes the active tab by route, not by position', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      catalog: catalog,
      initialLocation: ReelsRoutes.reels,
    );
    expect(activeTabLocation.value, ReelsRoutes.reels);

    await tester.tap(find.byTooltip('Нүүр'));
    await tester.pumpAndSettle();
    expect(activeTabLocation.value, HomeRoutes.home);
  });

  testWidgets('forgot password code flow works with supplied handlers', (
    tester,
  ) async {
    await pumpDollsApp(
      tester,
      initialLocation: AuthRoutes.login,
      modules: AppModules(
        auth: AuthModule(
          onRequestPasswordReset: (_) async {},
          onVerifyResetCode: (_, code) async => code == '1234',
          onUpdatePassword: (_, _) async {},
        ),
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Нууц үгээ мартсан?'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'name@example.com');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Код илгээх'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Код баталгаажуулах'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '1234');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(ResetPasswordPage), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'Aa1!aaaa');
    await tester.enterText(find.byType(TextField).at(1), 'Aa1!aaaa');
    final updateButton = find.widgetWithText(
      ElevatedButton,
      'Нууц үг шинэчлэх',
    );
    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('Нууц үг амжилттай шинэчлэгдлээ.'), findsOneWidget);
  });
}
