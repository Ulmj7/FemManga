import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/local_state.dart';
import '../../core/media/media_player.dart';
import '../../core/router/active_tab.dart';
import '../../core/widgets/catalog_auto_refresh.dart';
import '../manga_detail/manga_detail_routes.dart';
import 'application/short_video_feed.dart';
import 'data/short_videos_api.dart';
import 'presentation/reel_scene.dart';
import 'presentation/reel_footer_layout.dart';
import 'presentation/watch_meter.dart';
import 'reels_routes.dart';

class ReelsScreen extends ConsumerStatefulWidget {
  const ReelsScreen({super.key});

  @override
  ConsumerState<ReelsScreen> createState() => _ReelsState();
}

class _ReelsState extends ConsumerState<ReelsScreen> {
  static const _likesKey = 'reels.likes.v1';
  final _pages = PageController(keepPage: false);
  final sessions = <String, VideoSession>{};
  final playerKeys = <String, GlobalKey<MediaPreviewState>>{};
  List<String> _feedIds = const [];
  String? _activeId, _feedbackReelId, _pendingResumeId;
  int _index = 0, _feedGeneration = 0;
  bool _reconciling = false, _openingManga = false;
  Timer? _feedbackTimer;

  void like(String id, {bool onlyAdd = false}) {
    final feed = ref.read(shortVideoFeedProvider);
    if (feed != null && feed.contains(id)) {
      unawaited(_likeOnServer(feed, id, onlyAdd: onlyAdd));
      return;
    }
    final store = ref.read(localStateProvider);
    final likes = Map<String, Object?>.from(store.feature(_likesKey));
    if (!onlyAdd && likes[id] == true) {
      likes.remove(id);
    } else {
      likes[id] = true;
    }
    store.setFeature(_likesKey, likes);
    if (onlyAdd) _showLikeFeedback(id);
  }

  void _showLikeFeedback(String id) {
    _feedbackTimer?.cancel();
    setState(() => _feedbackReelId = id);
    _feedbackTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _feedbackReelId = null);
    });
  }

  // A server video's like is the account's, not the device's: the heart
  // follows the answer and goes back, with the reason, if it is refused.
  Future<void> _likeOnServer(
    ShortVideoFeed feed,
    String id, {
    required bool onlyAdd,
  }) async {
    if (onlyAdd) _showLikeFeedback(id);
    if (onlyAdd && feed.isLiked(id)) return;
    final failure = await feed.setLiked(id, !feed.isLiked(id));
    if (failure != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  bool _canResume(String id) =>
      mounted &&
      !_openingManga &&
      !_reconciling &&
      _activeId == id &&
      activeTabLocation.value == ReelsRoutes.reels &&
      TickerMode.valuesOf(context).enabled &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  void _resumeAfterFrame() {
    if (_pendingResumeId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _openingManga || _reconciling) return;
      final id = _pendingResumeId;
      _pendingResumeId = null;
      if (id != null && _canResume(id)) {
        playerKeys[id]?.currentState?.resumeAfterOverlay(true);
      }
    });
  }

  Future<void> openManga(ReelItem reel, MangaDetailData manga) async {
    if (_openingManga || _activeId != reel.id) return;
    final wasPlaying =
        playerKeys[reel.id]?.currentState?.pauseForOverlay() ?? false;
    setState(() => _openingManga = true);
    MediaFocus.pauseAll();
    try {
      await context.push<void>(
        MangaDetailRoutes.location(ReelsRoutes.reels, manga.id),
      );
    } finally {
      if (mounted) {
        setState(() => _openingManga = false);
        if (wasPlaying) _pendingResumeId = reel.id;
        _resumeAfterFrame();
      }
    }
  }

  // Keep the selected story, not its old numeric page, when the feed changes.
  void _reconcileFeed(List<ReelItem> reels) {
    final ids = [for (final reel in reels) reel.id];
    if (ids.length == _feedIds.length &&
        ids.indexed.every((entry) => entry.$2 == _feedIds[entry.$1])) {
      return;
    }
    final previousId = _activeId;
    final previousIndex = _index;
    final retained = ids.indexOf(previousId ?? '');
    final target = ids.isEmpty
        ? 0
        : retained >= 0
        ? retained
        : previousIndex.clamp(0, ids.length - 1).toInt();
    final wasPlaying =
        retained >= 0 &&
        (playerKeys[previousId]?.currentState?.controller?.value.isPlaying ??
            false);
    final hadFeed = _feedIds.isNotEmpty;
    final wasReconciling = _reconciling;
    _feedIds = ids;
    _index = target;
    _activeId = ids.isEmpty ? null : ids[target];
    if (_pendingResumeId != _activeId) _pendingResumeId = null;
    final generation = ++_feedGeneration;
    _reconciling =
        ids.isNotEmpty &&
        (wasReconciling || (hadFeed && target != previousIndex));
    if (!_reconciling) return;
    if (wasPlaying) _pendingResumeId = previousId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _feedGeneration) return;
      if (_pages.hasClients) _pages.jumpToPage(target);
      setState(() => _reconciling = false);
      _resumeAfterFrame();
    });
  }

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final feed = ref.watch(shortVideoFeedProvider);
    final store = ref.watch(localStateProvider);
    if (feed == null) return _screen(catalog, store, null);
    // The first page is asked for when the tab is first built.
    if (feed.status == ShortVideoFeedStatus.idle) {
      scheduleMicrotask(feed.ensureLoaded);
    }
    final screen = ListenableBuilder(
      listenable: feed,
      builder: (context, _) => _screen(catalog, store, feed),
    );
    if (!ref.watch(catalogAutoRefreshProvider)) return screen;
    return CatalogAutoRefresh(
      onRefresh: () async {
        await feed.refresh();
        if (mounted &&
            feed.videos.any(
              (video) => ref.read(catalogProvider).find(video.seriesId) == null,
            )) {
          await ref.read(catalogLoaderProvider)?.refresh(background: true);
        }
      },
      child: screen,
    );
  }

  /// The server's videos when it has any, else the catalogue's own reels (the
  /// bundled demo). Reels whose manga the catalogue lacks are left out.
  List<ReelItem> _reelsFrom(CatalogRepository catalog, ShortVideoFeed? feed) {
    final served = feed?.videos ?? const <ShortVideo>[];
    final all = served.isEmpty
        ? catalog.reels
        : [
            for (final video in served)
              ReelItem(
                id: video.id,
                mangaId: video.seriesId,
                video: MediaRef(video.playbackUrl, asset: false),
                caption: video.description,
              ),
          ];
    return all
        .where((reel) => catalog.find(reel.mangaId) != null)
        .toList(growable: false);
  }

  Widget _empty(ShortVideoFeed? feed) => switch (feed?.status) {
    ShortVideoFeedStatus.idle || ShortVideoFeedStatus.loading => const Center(
      child: CircularProgressIndicator(color: Colors.white54),
    ),
    ShortVideoFeedStatus.failed => ReelsEmptyState(
      message: feed?.error?.message,
      onRetry: feed?.load,
    ),
    _ => const ReelsEmptyState(),
  };

  // Playing time of a server video is reported as a view; a bundled reel has
  // no server to tell.
  Widget _metered(
    ShortVideoFeed? feed,
    String id,
    GlobalKey<MediaPreviewState> key,
    Widget player,
  ) => feed != null && feed.contains(id)
      ? WatchMeter(
          isPlaying: () {
            final value = key.currentState?.controller?.value;
            return value != null && value.isPlaying && !value.isBuffering;
          },
          onWatched: (ms) => unawaited(feed.addWatchTime(id, ms)),
          child: player,
        )
      : player;

  Widget _screen(
    CatalogRepository catalog,
    LocalState store,
    ShortVideoFeed? feed,
  ) {
    final reels = _reelsFrom(catalog, feed);
    _reconcileFeed(reels);
    final generation = _feedGeneration;
    return Scaffold(
      backgroundColor: ReelScene.background,
      body: reels.isEmpty
          ? _empty(feed)
          : ListenableBuilder(
              listenable: store,
              builder: (context, _) => ValueListenableBuilder<String?>(
                valueListenable: activeTabLocation,
                builder: (context, tab, _) => PageView.builder(
                  key: const PageStorageKey('reel-feed'),
                  controller: _pages,
                  scrollDirection: Axis.vertical,
                  itemCount: reels.length,
                  findChildIndexCallback: (key) {
                    if (key is! ValueKey<String>) return null;
                    final found = reels.indexWhere(
                      (reel) => key.value == 'reel-scene-${reel.id}',
                    );
                    return found < 0 ? null : found;
                  },
                  onPageChanged: (value) {
                    if (_reconciling || generation != _feedGeneration) return;
                    final selected = reels[value].id;
                    if (_activeId == selected) return;
                    MediaFocus.pauseAll();
                    _feedbackTimer?.cancel();
                    setState(() {
                      _index = value;
                      _activeId = selected;
                      _feedbackReelId = null;
                      _pendingResumeId = null;
                    });
                    // Nearing the end of what is loaded: ask for the next page.
                    if (value >= reels.length - 3) unawaited(feed?.loadMore());
                  },
                  itemBuilder: (context, i) {
                    final reel = reels[i];
                    final manga = catalog.find(reel.mangaId)!;
                    final key = playerKeys.putIfAbsent(
                      reel.id,
                      () => GlobalKey<MediaPreviewState>(),
                    );
                    final session = sessions.putIfAbsent(
                      reel.id,
                      VideoSession.new,
                    );
                    return ReelScene(
                      key: ValueKey('reel-scene-${reel.id}'),
                      reel: reel,
                      manga: manga,
                      position: i + 1,
                      count: reels.length,
                      liked: feed != null && feed.contains(reel.id)
                          ? feed.isLiked(reel.id)
                          : store.feature(_likesKey)[reel.id] == true,
                      muted: session.muted,
                      showLikeFeedback: _feedbackReelId == reel.id,
                      onLike: () => like(reel.id),
                      onOpenManga: () => openManga(reel, manga),
                      onToggleSound: () => setState(() {
                        final player = key.currentState;
                        if (player != null) {
                          player.toggleMute();
                        } else {
                          session.muted = !session.muted;
                        }
                      }),
                      video: reel.id == _activeId && tab == ReelsRoutes.reels
                          ? _metered(
                              feed,
                              reel.id,
                              key,
                              MediaPreview(
                                key: key,
                                media: reel.video,
                                autoplay:
                                    !_openingManga &&
                                    !_reconciling &&
                                    TickerMode.valuesOf(context).enabled &&
                                    (ModalRoute.of(context)?.isCurrent ?? true),
                                session: session,
                                overlayControls: true,
                                looping: true,
                                showMuteControl: false,
                                showPlaybackProgress: true,
                                playbackProgressOverlayBottom:
                                    ReelFooterLayout.progressBottomInset(
                                      context,
                                    ),
                                playbackProgressOverlayHeight:
                                    ReelFooterLayout.progressHeight,
                                onDoubleTap: () => like(reel.id, onlyAdd: true),
                              ),
                            )
                          : null,
                    );
                  },
                ),
              ),
            ),
    );
  }
}
