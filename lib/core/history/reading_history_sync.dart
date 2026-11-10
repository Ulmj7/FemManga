import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local_state.dart';
import '../network/api_failure.dart';
import '../network/api_json.dart';
import 'reading_history_api.dart';

class _Entry {
  _Entry({required this.fresh});

  /// Recorded in this app run and not yet attempted. A lone fresh entry is a
  /// live position update; anything else is a backlog to synchronize.
  bool fresh;
}

class _Queue {
  bool merging = false;
  final Map<String, _Entry> pending = {};
  final Map<String, int> sent = {};
}

class _Row {
  const _Row(this.id, this.progress, this.readAt, this.fresh);
  final String id;
  final int progress;
  final DateTime readAt;
  final bool fresh;
}

/// Sends what the viewer has really read to the account, and reads it back.
///
/// Every reading position already goes through [LocalState.checkpoint]; this
/// observes those and keeps a durable per-account queue of episodes whose
/// latest position the server has not acknowledged. Positions are throttled,
/// so scrolling never floods the API, and are flushed when reading stops.
///
/// Only episodes with real server ids are sent, and only for the account that
/// was signed in when they were read.
class ReadingHistorySync extends ChangeNotifier with WidgetsBindingObserver {
  ReadingHistorySync({
    required this.api,
    required this.local,
    DateTime Function()? now,
    this.firstDelay = const Duration(seconds: 2),
    this.throttle = const Duration(seconds: 15),
  }) : _now = now ?? DateTime.now {
    _restore();
    local.addCheckpointListener(record);
  }

  static const _key = 'history.sync.v1';

  final ReadingHistoryApi api;
  final LocalState local;
  final DateTime Function() _now;

  /// Wait before the first send after a quiet period, so the position settles.
  final Duration firstDelay;

  /// Minimum gap between sends while reading continues.
  final Duration throttle;

  final Map<String, _Queue> _queues = {};
  String? _userId, _legacyOwner;
  List<HistoryEntry> _server = const [];
  Timer? _timer;
  Future<void>? _running;
  DateTime? _lastSend, _blockedUntil;
  int _epoch = 0, _failures = 0;
  bool _disposed = false, _attached = false;

  /// The last failure, for diagnostics. History never interrupts reading.
  String? error;

  int get pendingCount => _queue?.pending.length ?? 0;
  bool get hasPending => pendingCount > 0;
  _Queue? get _queue => _userId == null ? null : _queues[_userId!];

  /// Whole percent of an episode that was actually read. Only a position at
  /// the very end counts as 100.
  static int percent(double fraction) {
    if (!fraction.isFinite) return 0;
    return fraction >= .9995 ? 100 : (fraction * 100).floor().clamp(0, 99);
  }

  /// Stops syncing in the background when the app is paused.
  void attachLifecycle() {
    if (_attached) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Later, so a reader that saves its final position in this same
    // notification is included.
    if (state != AppLifecycleState.resumed) Timer.run(() => unawaited(flush()));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- account ----------------------------------------------------------

  /// Selects the signed-in account. The first account to sign in on a device
  /// adopts the reading history that was saved before accounts existed.
  void bindUser(String? userId) {
    if (_userId == userId) return;
    _epoch++;
    _timer?.cancel();
    _timer = null;
    _running = null;
    _userId = userId;
    _server = const [];
    _failures = 0;
    _blockedUntil = null;
    error = null;
    if (userId != null) {
      final queue = _queues.putIfAbsent(userId, _Queue.new);
      if (_legacyOwner == null && local.persistenceError == null) {
        _legacyOwner = userId;
        final legacy = local.history.keys.where(isUuid).toList();
        queue.merging = legacy.isNotEmpty;
        for (final id in legacy) {
          queue.pending.putIfAbsent(id, () => _Entry(fresh: false));
        }
        _persist();
      }
      if (queue.pending.isNotEmpty) _schedule(firstDelay);
    }
    _notify();
  }

  // ---- recording ---------------------------------------------------------

  /// Called for every saved reading position.
  void record(ReadingCheckpoint checkpoint) {
    final owner = _userId;
    if (owner == null || _disposed || !isUuid(checkpoint.chapterId)) return;
    final queue = _queues.putIfAbsent(owner, _Queue.new);
    if (!queue.pending.containsKey(checkpoint.chapterId)) {
      queue.pending[checkpoint.chapterId] = _Entry(fresh: true);
      _persist();
    }
    _schedule(_delay());
  }

  Duration _delay() {
    final last = _lastSend;
    if (last == null) return firstDelay;
    final wait = throttle - _now().difference(last);
    return wait.isNegative || wait < firstDelay ? firstDelay : wait;
  }

  void _schedule(Duration delay) {
    if (_timer != null || _running != null || _disposed) return;
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(flush());
    });
  }

  // ---- sending -----------------------------------------------------------

  /// Sends the queue now (reader closed, app paused). Never throws.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return _running ??= _run();
  }

  Future<void> _run() async {
    final epoch = _epoch;
    final owner = _userId;
    try {
      if (owner == null) return;
      final queue = _queues[owner];
      if (queue == null || queue.pending.isEmpty) return;
      final blocked = _blockedUntil;
      if (blocked != null && _now().isBefore(blocked)) {
        _retryAt(blocked);
        return;
      }
      _blockedUntil = null;
      // Each episode goes out at most once per run. A position that moves
      // while a request is in flight waits for the next throttled run, so
      // continuous scrolling can never turn into a continuous stream.
      final attempted = <String>{};
      while (!_disposed && epoch == _epoch) {
        final rows = _collect(queue, attempted);
        if (rows.isEmpty) break;
        attempted.addAll(rows.map((row) => row.id));
        try {
          await _transmit(queue, rows);
          if (_disposed || epoch != _epoch) return;
          _confirm(queue, rows);
          _failures = 0;
          error = null;
        } on ApiFailure catch (failure) {
          if (_disposed || epoch != _epoch) return;
          if (!await _recover(owner, queue, rows, failure, epoch)) break;
        }
      }
    } finally {
      if (epoch == _epoch) {
        _running = null;
        _lastSend = _now();
        if (!_disposed && (_queues[owner]?.pending.isNotEmpty ?? false)) {
          if (_failures == 0 && _blockedUntil == null) _schedule(throttle);
        }
      }
    }
  }

  List<_Row> _collect(_Queue queue, Set<String> attempted) {
    final rows = <_Row>[];
    final stale = <String>[];
    for (final entry in queue.pending.entries) {
      if (attempted.contains(entry.key)) continue;
      final checkpoint = local.history[entry.key];
      if (checkpoint == null) {
        stale.add(entry.key);
        continue;
      }
      final progress = percent(checkpoint.progress);
      if (queue.sent[entry.key] == progress && !queue.merging) {
        stale.add(entry.key);
        continue;
      }
      rows.add(
        _Row(entry.key, progress, checkpoint.updatedAt, entry.value.fresh),
      );
      if (rows.length == ReadingHistoryApi.maxBatch) break;
    }
    if (stale.isNotEmpty) {
      stale.forEach(queue.pending.remove);
      _settle(queue);
    }
    return rows;
  }

  Future<void> _transmit(_Queue queue, List<_Row> rows) {
    if (rows.length == 1 && rows.single.fresh && !queue.merging) {
      final row = rows.single;
      return api.save(episodeId: row.id, progress: row.progress);
    }
    return api.sync([
      for (final row in rows)
        HistorySyncItem(
          episodeId: row.id,
          progress: row.progress,
          readAt: row.readAt,
        ),
    ]);
  }

  /// An empty queue is no longer a migration.
  void _settle(_Queue queue) {
    if (queue.pending.isEmpty) queue.merging = false;
    _persist();
  }

  /// Removes acknowledged rows, unless the position moved while in flight.
  void _confirm(_Queue queue, Iterable<_Row> rows) {
    for (final row in rows) {
      queue.sent[row.id] = row.progress;
      final now = local.history[row.id];
      final moved = now != null && percent(now.progress) != row.progress;
      if (!moved) queue.pending.remove(row.id);
    }
    _settle(queue);
  }

  /// Returns whether sending can continue with the rest of the queue.
  Future<bool> _recover(
    String owner,
    _Queue queue,
    List<_Row> rows,
    ApiFailure failure,
    int epoch,
  ) async {
    error = failure.message;
    if (!failure.isPermanentRejection) {
      // A row that has failed once is backlog: it is retried as a dated sync.
      for (final row in rows) {
        queue.pending[row.id]?.fresh = false;
      }
    }
    if (failure.isRateLimited) {
      // Never below the first-send delay: `Retry-After: 0` must not become a
      // request loop.
      final wait = failure.retryAfter ?? const Duration(minutes: 1);
      _blockedUntil = _now().add(wait < firstDelay ? firstDelay : wait);
      _retryAt(_blockedUntil!);
      return false;
    }
    if (failure.isPermanentRejection) {
      // One bad row must not hold back the others: find it row by row.
      if (rows.length > 1) {
        for (final row in rows) {
          try {
            await api.save(episodeId: row.id, progress: row.progress);
            if (_disposed || epoch != _epoch) return false;
            _confirm(queue, [row]);
          } on ApiFailure catch (each) {
            if (_disposed || epoch != _epoch) return false;
            if (!each.isPermanentRejection) {
              return _recover(owner, queue, [row], each, epoch);
            }
            queue.pending.remove(row.id);
            _settle(queue);
          }
        }
        return true;
      }
      queue.pending.remove(rows.single.id);
      _settle(queue);
      return true;
    }
    // Offline, server trouble or an expired session: keep everything.
    _failures++;
    final seconds = 30 * (1 << (_failures - 1).clamp(0, 5));
    _retryAt(_now().add(Duration(seconds: seconds.clamp(30, 600))));
    return false;
  }

  void _retryAt(DateTime moment) {
    final wait = moment.difference(_now());
    _timer?.cancel();
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () {
      _timer = null;
      unawaited(flush());
    });
  }

  // ---- reading back ------------------------------------------------------

  /// Loads the account's history from the server. Never throws; on failure the
  /// previous result is kept.
  Future<void> pull() async {
    final owner = _userId;
    if (owner == null) return;
    final epoch = _epoch;
    try {
      final rows = await api.fetch();
      if (_disposed || epoch != _epoch || owner != _userId) return;
      _server = rows;
      _notify();
    } on ApiFailure catch (failure) {
      if (!_disposed && epoch == _epoch) error = failure.message;
    }
  }

  List<HistoryEntry> get serverEntries => List.unmodifiable(_server);

  /// The most recent position the server holds for [seriesId].
  HistoryEntry? latestFor(String seriesId) {
    HistoryEntry? best;
    for (final entry in _server) {
      if (entry.seriesId != seriesId || entry.progress == null) continue;
      final at = entry.readAt;
      final bestAt = best?.readAt;
      if (best == null ||
          (at != null && (bestAt == null || at.isAfter(bestAt)))) {
        best = entry;
      }
    }
    return best;
  }

  /// A reading position for a series that was last read on another device.
  /// The server stores a percentage, not a page, so it resumes the chapter
  /// from its start and tells the Detail screen whether it was finished.
  ReadingCheckpoint? remoteCheckpointFor(String seriesId) {
    final entry = latestFor(seriesId);
    final progress = entry?.progress;
    if (entry == null || progress == null) return null;
    return ReadingCheckpoint(
      mangaId: seriesId,
      chapterId: entry.episodeId,
      pageId: '',
      pageIndex: 0,
      relativeOffset: 0,
      updatedAt: entry.readAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      progress: progress / 100,
    );
  }

  // ---- storage -----------------------------------------------------------

  void _restore() {
    final raw = local.feature(_key);
    _legacyOwner = raw['legacyOwner'] as String?;
    final users = raw['users'];
    if (users is! Map) return;
    for (final user in users.entries) {
      if (user.key is! String || user.value is! Map) continue;
      final json = user.value as Map;
      final queue = _Queue()..merging = json['merging'] == true;
      final pending = json['pending'];
      if (pending is List) {
        for (final id in pending) {
          if (id is String && isUuid(id)) {
            queue.pending[id] = _Entry(fresh: false);
          }
        }
      }
      _queues[user.key as String] = queue;
    }
  }

  void _persist() {
    local.setFeature(_key, {
      'legacyOwner': _legacyOwner,
      'users': {
        for (final user in _queues.entries)
          if (user.value.pending.isNotEmpty || user.value.merging)
            user.key: {
              'merging': user.value.merging,
              'pending': user.value.pending.keys.toList(),
            },
      },
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    _timer?.cancel();
    local.removeCheckpointListener(record);
    if (_attached) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// `null` keeps history on the device only (demo catalog and widget tests).
final readingHistoryProvider = Provider<ReadingHistorySync?>((ref) => null);
