import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/home_feed_data.dart';
import '../../core/router/floating_tab_layout.dart';
import '../../core/network/api_failure.dart';
import '../manga_detail/manga_detail_routes.dart';
import 'application/rank_providers.dart';
import 'domain/rank_user.dart';
import 'presentation/manhwa_podium.dart';
import 'presentation/rank_style.dart';
import 'presentation/rank_widgets.dart';
import 'rank_routes.dart';

const _overlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: RankStyle.background,
  systemNavigationBarIconBrightness: Brightness.light,
);

class RankScreen extends ConsumerStatefulWidget {
  const RankScreen({super.key});

  @override
  ConsumerState<RankScreen> createState() => _RankScreenState();
}

class _RankScreenState extends ConsumerState<RankScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  late final CurvedAnimation _glow = CurvedAnimation(
    parent: _pulse,
    curve: Curves.easeInOut,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    _pulse.dispose();
    super.dispose();
  }

  Widget _refreshable(Widget child) => ref.watch(rankRepositoryProvider) == null
      ? child
      : RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(remoteRankUsersProvider);
            try {
              await ref.read(remoteRankUsersProvider.future);
            } catch (_) {}
          },
          child: child,
        );

  @override
  Widget build(BuildContext context) {
    if (ref.watch(rankShowsManhwaProvider)) return _manhwaRanking();
    final source = ref.watch(rankRepositoryProvider);
    final state = source == null ? null : ref.watch(remoteRankUsersProvider);
    final users = source == null
        ? ref.watch(rankUsersProvider)
        : state?.asData?.value ?? const <RankUser>[];
    final currentUser = source == null
        ? ref.watch(rankCurrentUserProvider)
        : ref.watch(rankOwnAccountProvider) ??
              users
                  .where((u) => u.id == ref.watch(rankAccountIdProvider))
                  .firstOrNull;
    final footerBottom =
        FloatingTabLayout.contentBottomInset(context) -
        FloatingTabLayout.contentGap;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _overlayStyle,
      child: Scaffold(
        backgroundColor: const Color(0xFF10141B),
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => _refreshable(
                    SingleChildScrollView(
                      key: const PageStorageKey('rank-scroll'),
                      physics: source == null
                          ? null
                          : const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: RankBackdrop(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: footerBottom + 170,
                            ),
                            child: _rankingContent(
                              users,
                              loading: state?.isLoading ?? false,
                              error: state?.error,
                              live: source != null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: footerBottom,
                child: currentUser == null
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          state?.isLoading == true
                              ? 'Эрэмбэ ачаалж байна…'
                              : state?.hasError == true
                              ? 'Эрэмбийг дахин ачаална уу.'
                              : 'Таны байр энэ жагсаалтад алга.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : RankOwnCard(user: currentUser, glow: _glow),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rankingContent(
    List<RankUser> users, {
    bool loading = false,
    Object? error,
    bool live = false,
  }) => Column(
    children: [
      _header(),
      if (loading)
        const Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        )
      else if (error != null)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(ApiFailure.from(error).message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => ref.invalidate(remoteRankUsersProvider),
                child: const Text('Дахин оролдох'),
              ),
            ],
          ),
        )
      else if (live && users.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Эрэмбийн мэдээлэл одоогоор алга.',
            textAlign: TextAlign.center,
          ),
        )
      else
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 768),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  RankPodium(
                    users: users.where((u) => (u.rank ?? 999) <= 3).toList(),
                    glow: _glow,
                  ),
                  const RankTableHeader(),
                  if (users.every((u) => (u.rank ?? 999) <= 3))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'Одоогоор өөр хэрэглэгч байхгүй байна.',
                        textAlign: TextAlign.center,
                        style: RankStyle.type(
                          14,
                          weight: FontWeight.w500,
                          color: RankStyle.muted,
                          height: 10 / 7,
                        ),
                      ),
                    ),
                  for (final entry
                      in users.where((u) => (u.rank ?? 999) > 3).indexed) ...[
                    if (entry.$1 > 0) const SizedBox(height: 12),
                    RankUserRow(
                      key: ValueKey(entry.$2.id),
                      user: entry.$2,
                      glow: _glow,
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: RankStyle.points.withValues(alpha: .5),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );

  /// The top three manhwa Admin chose under Manage Home.
  Widget _manhwaRanking() {
    final home = ref.watch(catalogProvider).home;
    final loader = ref.watch(catalogLoaderProvider);
    final ranks = home.display?.manhwaRanks ?? const <MangaPreview>[];
    final error = loader?.homeError;
    final Widget body;
    if (ranks.isNotEmpty) {
      body = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ManhwaPodium(
              items: ranks,
              onOpen: (id) => context.push(
                MangaDetailRoutes.location(RankRoutes.ranking, id),
              ),
            ),
          ),
        ),
      );
    } else if (home.state == FeedState.loading) {
      body = const Padding(
        padding: EdgeInsets.all(32),
        child: CircularProgressIndicator(),
      );
    } else if (error != null && home.display == null) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(error, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: loader?.refresh,
              child: const Text('Дахин оролдох'),
            ),
          ],
        ),
      );
    } else {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Шилдэг манхва одоогоор сонгогдоогүй байна.',
          textAlign: TextAlign.center,
        ),
      );
    }
    final content = Column(
      children: [
        _header(),
        Text(
          'Шилдэг 3 манхва',
          textAlign: TextAlign.center,
          style: RankStyle.type(
            14,
            weight: FontWeight.w500,
            color: RankStyle.muted,
          ),
        ),
        body,
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _overlayStyle,
      child: Scaffold(
        backgroundColor: const Color(0xFF10141B),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scroll = SingleChildScrollView(
                key: const PageStorageKey('rank-manhwa-scroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: RankBackdrop(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: FloatingTabLayout.contentBottomInset(context),
                      ),
                      child: content,
                    ),
                  ),
                ),
              );
              return loader == null
                  ? scroll
                  : RefreshIndicator(onRefresh: loader.refresh, child: scroll);
            },
          ),
        ),
      ),
    );
  }

  Widget _header() => Semantics(
    header: true,
    child: SizedBox(
      width: double.infinity,
      height: 72,
      child: Center(
        child: Text(
          'Эрэмбэ',
          textAlign: TextAlign.center,
          style: RankStyle.type(20, color: Colors.white, height: 1.4),
        ),
      ),
    ),
  );
}
