import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/short_videos_api.dart';

enum ShortVideoFeedStatus { idle, loading, ready, failed, unavailable }

/// The Reel tab's server feed: pages of `GET /short-videos/feed` in the order
/// the server fixed for this session, and the viewer's likes on them.
///
/// It follows the signed-in account (`hasLiked` is the viewer's own), asks for
/// the first page only when a screen needs it, and never lets a late answer
/// from a previous account or feed session reach the list.
class ShortVideoFeed extends ChangeNotifier {
  ShortVideoFeed(this.api, {this.pageSize = 10});

  final ShortVideosApi api;
  final int pageSize;

  List<ShortVideo> _videos = const [];
  String? _next;
  String? _userId;
  Future<void>? _loading;
  final Set<String> _liking = {};
  final Map<String, int> _watchedMs = {};
  final Set<String> _viewSent = {};
  int _epoch = 0;
  int _reactionRevision = 0;
  bool _disposed = false;

  ShortVideoFeedStatus status = ShortVideoFeedStatus.idle;

  /// The last failure, for the retry state. `SHORT_VIDEO_DISABLED` is not one.
  ApiFailure? error;

  List<ShortVideo> get videos => List.unmodifiable(_videos);
  bool get hasMore => _next != null;
  bool isLiked(String id) => _find(id)?.hasLiked ?? false;
  bool contains(String id) => _find(id) != null;

  ShortVideo? _find(String id) {
    for (final video in _videos) {
      if (video.id == id) return video;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Selects the signed-in account. A different account sees a new feed.
  void bindUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;
    _epoch++;
    _videos = const [];
    _next = null;
    _loading = null;
    _liking.clear();
    _watchedMs.clear();
    _viewSent.clear();
    error = null;
    status = ShortVideoFeedStatus.idle;
    _notify();
  }

  /// Loads the first page once; a screen calls this when it first needs it.
  Future<void> ensureLoaded() =>
      status == ShortVideoFeedStatus.idle ? load() : Future.value();

  /// Starts the feed again from its first page: the retry button, and the
  /// recovery from an expired session. The server reshuffles it.
  Future<void> load() {
    return _start(background: false);
  }

  Future<void> refresh() => _start(background: true);

  Future<void> _start({required bool background}) {
    final running = _loading;
    if (running != null) return running;
    final operation = _loading = _loadFirst(background: background);
    return operation.whenComplete(() {
      if (identical(_loading, operation)) _loading = null;
    });
  }

  Future<void> _loadFirst({required bool background}) async {
    final epoch = _epoch;
    final reactionRevision = _reactionRevision;
    if (!background) {
      status = ShortVideoFeedStatus.loading;
      error = null;
      _notify();
    }
    try {
      final previousCount = background ? _videos.length : 0;
      var page = await api.feed(limit: pageSize);
      var videos = _unique(page.videos);
      while (!_disposed &&
          epoch == _epoch &&
          videos.length < previousCount &&
          page.nextCursor != null) {
        final cursor = page.nextCursor;
        page = await api.feed(limit: pageSize, cursor: cursor);
        final combined = _unique([...videos, ...page.videos]);
        if (combined.length == videos.length || page.nextCursor == cursor) {
          break;
        }
        videos = combined;
      }
      if (_disposed || epoch != _epoch) return;
      if (background &&
          (_liking.isNotEmpty || reactionRevision != _reactionRevision)) {
        return;
      }
      _videos = videos;
      _next = page.nextCursor;
      status = ShortVideoFeedStatus.ready;
      error = null;
    } on ApiFailure catch (failure) {
      if (_disposed || epoch != _epoch) return;
      if (background && status == ShortVideoFeedStatus.ready) return;
      _fail(failure);
    }
    _notify();
  }

  void _fail(ApiFailure failure) {
    final off = failure.code == 'SHORT_VIDEO_DISABLED';
    if (off) {
      status = ShortVideoFeedStatus.unavailable;
      error = null;
    } else {
      // A restart that fails keeps the videos already loaded on screen.
      status = _videos.isEmpty
          ? ShortVideoFeedStatus.failed
          : ShortVideoFeedStatus.ready;
      error = failure;
    }
  }

  /// Appends the next page. Does nothing at the end, or while loading.
  Future<void> loadMore() async {
    final cursor = _next;
    if (cursor == null ||
        status != ShortVideoFeedStatus.ready ||
        _loading != null) {
      return;
    }
    final epoch = _epoch;
    final operation = _loading = _loadPage(cursor, epoch);
    await operation.whenComplete(() {
      if (identical(_loading, operation)) _loading = null;
    });
  }

  Future<void> _loadPage(String cursor, int epoch) async {
    try {
      final page = await api.feed(cursor: cursor, limit: pageSize);
      if (_disposed || epoch != _epoch) return;
      _videos = _unique([..._videos, ...page.videos]);
      _next = page.nextCursor;
    } on ApiFailure catch (failure) {
      if (_disposed || epoch != _epoch) return;
      if (failure.statusCode == 410 || failure.code == 'VIDEO_CURSOR_INVALID') {
        // The 30 minute session is gone: begin again, as the API asks.
        _loading = null;
        await load();
        return;
      }
      // Keep what is on screen; the next swipe near the end tries again.
      error = failure;
    }
    _notify();
  }

  List<ShortVideo> _unique(Iterable<ShortVideo> videos) {
    final seen = <String>{};
    return [
      for (final video in videos)
        if (seen.add(video.id)) video,
    ];
  }

  /// Likes or unlikes [id]. The heart changes at once and goes back if the
  /// server refuses; one request per video is in flight at a time. Returns the
  /// refusal, or null when the server agreed.
  Future<ApiFailure?> setLiked(String id, bool liked) async {
    final before = _find(id);
    if (before == null || before.hasLiked == liked || !_liking.add(id)) {
      return null;
    }
    _reactionRevision++;
    final epoch = _epoch;
    _replace(before.withLike(hasLiked: liked));
    _notify();
    try {
      final count = await (liked ? api.like(id) : api.unlike(id));
      if (_disposed || epoch != _epoch) return null;
      _replace(_find(id)?.withLike(hasLiked: liked, likeCount: count));
      return null;
    } on ApiFailure catch (failure) {
      if (_disposed || epoch != _epoch) return null;
      _replace(_find(id)?.withLike(hasLiked: before.hasLiked));
      return failure;
    } finally {
      if (epoch == _epoch) _liking.remove(id);
      _notify();
    }
  }

  /// A view is reported after this much playing time.
  static const viewAfterMs = 3000;

  /// The playing time after which [video] counts: 3 seconds, or its whole
  /// length rounded up to a millisecond when it is shorter, as the server
  /// counts it.
  static int viewThresholdMs(ShortVideo video) {
    final whole = ((video.durationSeconds ?? 0) * 1000).ceil();
    return whole > 0 && whole < viewAfterMs ? whole : viewAfterMs;
  }

  /// Adds [ms] of playing time to [id] and reports the view once it is enough.
  /// A view is a best-effort metric: a refusal is never shown. Only an
  /// outcome that may change (offline, a server fault) lets the video earn
  /// another try, after another full stretch of playing.
  Future<void> addWatchTime(String id, int ms) async {
    final video = _find(id);
    if (video == null || ms <= 0 || _viewSent.contains(id)) return;
    final watched = _watchedMs[id] = (_watchedMs[id] ?? 0) + ms;
    if (watched < viewThresholdMs(video)) return;
    _viewSent.add(id);
    final epoch = _epoch;
    try {
      await api.view(id, watchedMs: watched);
    } on ApiFailure catch (failure) {
      if (_disposed || epoch != _epoch || !failure.outcomeUnknown) return;
      _watchedMs.remove(id);
      _viewSent.remove(id);
    }
  }

  void _replace(ShortVideo? video) {
    if (video == null) return;
    _videos = [for (final v in _videos) v.id == video.id ? video : v];
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}

/// `null` keeps the Reel tab on the catalogue's own reels (demo catalogue and
/// widget tests).
final shortVideoFeedProvider = Provider<ShortVideoFeed?>((ref) => null);
