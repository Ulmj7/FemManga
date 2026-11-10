import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_failure.dart';
import 'comment_models.dart';
import 'comments_api.dart';

enum CommentLoad { idle, loading, ready, failed }

/// The replies of one top-level comment. They start as the preview that came
/// with the comment and are completed from `GET /comments/{parentId}/replies`.
class CommentReplies {
  CommentReplies(List<ApiComment> preview) : items = [...preview];

  final List<ApiComment> items;
  String? nextCursor;
  bool loading = false;
  ApiFailure? error;

  /// Whether the replies endpoint has answered at least once.
  bool fetched = false;

  bool get hasMore => nextCursor != null;
}

/// All loaded state of one comment target. Mutated only by [CommentsService].
class CommentThread {
  CommentThread(this.target);

  final CommentTarget target;
  CommentLoad status = CommentLoad.idle;
  ApiFailure? error;
  final List<ApiComment> comments = [];
  String? nextCursor;
  bool loadingMore = false;
  ApiFailure? moreError;
  final Map<String, CommentReplies> replies = {};
  DateTime? loadedAt;

  /// Bumped by every (re)load. A page requested earlier is dropped on arrival.
  int _epoch = 0;

  bool get hasMore => nextCursor != null;
}

/// Server-backed comments for any number of targets.
///
/// Every request is tagged with the session it was made in, and every list with
/// the load it belongs to, so a response that arrives after a sign-out, an
/// account change or a refresh can never overwrite newer state.
class CommentsService extends ChangeNotifier {
  CommentsService({
    required this._api,
    this._currentUserId,
    DateTime Function()? now,
    this.staleAfter = const Duration(minutes: 2),
  }) : _now = now ?? DateTime.now;

  final CommentsApi _api;
  final String? Function()? _currentUserId;
  final DateTime Function() _now;

  /// How long a loaded thread is trusted when its screen is opened again.
  final Duration staleAfter;

  final Map<String, CommentThread> _threads = {};
  final Map<String, Future<void>> _loading = {};
  final Set<String> _hearting = {}, _busy = {};
  String? _boundUser;
  int _generation = 0;
  bool _disposed = false;

  String? get currentUserId => _currentUserId?.call();

  bool owns(ApiComment comment) {
    final me = currentUserId;
    return me != null && comment.authorId.isNotEmpty && comment.authorId == me;
  }

  CommentThread thread(CommentTarget target) =>
      _threads.putIfAbsent(target.key, () => CommentThread(target));

  CommentThread? peek(CommentTarget target) => _threads[target.key];

  bool isHearting(String commentId) => _hearting.contains(commentId);

  /// An edit or delete of [commentId] is in flight.
  bool isBusy(String commentId) => _busy.contains('comment:$commentId');

  bool _stale(int generation) => _disposed || generation != _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// A new account (or none) sees none of the previous account's threads.
  void bindUser(String? userId) {
    if (_boundUser == userId) return;
    _boundUser = userId;
    reset();
  }

  void reset() {
    _generation++;
    _threads.clear();
    _loading.clear();
    _hearting.clear();
    _busy.clear();
    _notify();
  }

  /// Safe to call while building: the request starts after the frame.
  void ensureLoaded(CommentTarget target) {
    final thread = this.thread(target);
    final loadedAt = thread.loadedAt;
    final stale =
        thread.status == CommentLoad.ready &&
        loadedAt != null &&
        _now().difference(loadedAt) > staleAfter;
    if (thread.status != CommentLoad.idle && !stale) return;
    scheduleMicrotask(() {
      if (_disposed) return;
      final current = this.thread(target);
      if (current.status == CommentLoad.idle) {
        unawaited(load(target));
      } else if (current.status == CommentLoad.ready) {
        unawaited(load(target, silent: true));
      }
    });
  }

  /// Loads the first page. [silent] keeps a list that is already on screen
  /// instead of replacing it with a spinner while it refreshes.
  Future<void> load(CommentTarget target, {bool silent = false}) {
    final pending = _loading[target.key];
    if (pending != null) return pending;
    final thread = this.thread(target);
    final generation = _generation;
    final epoch = ++thread._epoch;
    if (!silent || thread.status != CommentLoad.ready) {
      thread.status = CommentLoad.loading;
      thread.error = null;
      _notify();
    }
    late final Future<void> run;
    run = _load(thread, generation, epoch, silent).whenComplete(() {
      if (identical(_loading[target.key], run)) _loading.remove(target.key);
    });
    return _loading[target.key] = run;
  }

  Future<void> _load(
    CommentThread thread,
    int generation,
    int epoch,
    bool silent,
  ) async {
    try {
      final page = await _api.list(thread.target);
      if (_stale(generation) || thread._epoch != epoch) return;
      thread.comments
        ..clear()
        ..addAll(_unique(page.items));
      thread
        ..nextCursor = page.nextCursor
        ..status = CommentLoad.ready
        ..error = null
        ..loadingMore = false
        ..moreError = null
        ..loadedAt = _now();
      if (silent) {
        // Replies already on screen stay, but are re-checked against the
        // refreshed counts instead of being trusted as complete.
        final alive = {for (final comment in thread.comments) comment.id};
        thread.replies.removeWhere((id, _) => !alive.contains(id));
        for (final state in thread.replies.values) {
          state.fetched = false;
        }
      } else {
        thread.replies.clear();
      }
    } on ApiFailure catch (error) {
      if (_stale(generation) || thread._epoch != epoch) return;
      thread.loadingMore = false;
      if (!(silent && thread.status == CommentLoad.ready)) {
        thread
          ..status = CommentLoad.failed
          ..error = error;
      }
    }
    _notify();
  }

  List<ApiComment> _unique(Iterable<ApiComment> items) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(item.id)) item,
    ];
  }

  /// Requests the next page after `nextCursor`; stops when it is `null`.
  Future<void> loadMore(CommentTarget target) async {
    final thread = this.thread(target);
    final cursor = thread.nextCursor;
    if (cursor == null ||
        thread.loadingMore ||
        thread.status != CommentLoad.ready) {
      return;
    }
    final generation = _generation, epoch = thread._epoch;
    thread
      ..loadingMore = true
      ..moreError = null;
    _notify();
    CommentPage? page;
    ApiFailure? failure;
    try {
      page = await _api.list(target, cursor: cursor);
    } on ApiFailure catch (error) {
      failure = error;
    }
    if (_stale(generation) || thread._epoch != epoch) return;
    thread.loadingMore = false;
    if (page != null) {
      final known = {for (final comment in thread.comments) comment.id};
      final fresh = [
        for (final comment in page.items)
          if (known.add(comment.id)) comment,
      ];
      thread.comments.addAll(fresh);
      // A page that adds nothing ends the list, so a server that repeats a
      // cursor can never keep the screen paging forever.
      thread.nextCursor = fresh.isEmpty || page.nextCursor == cursor
          ? null
          : page.nextCursor;
    } else {
      thread.moreError = failure;
    }
    _notify();
  }

  /// The replies of [parentId], created from its preview on first use.
  CommentReplies? repliesOf(CommentTarget target, String parentId) {
    final thread = this.thread(target);
    final existing = thread.replies[parentId];
    if (existing != null) return existing;
    final root = _topLevel(thread, parentId);
    if (root == null) return null;
    return thread.replies[parentId] = CommentReplies(root.replies);
  }

  /// Whether more replies exist than are known locally.
  bool hasUnloadedReplies(CommentTarget target, String parentId) {
    final root = _topLevel(thread(target), parentId);
    final state = repliesOf(target, parentId);
    if (root == null || state == null) return false;
    return state.hasMore ||
        (!state.fetched && root.replyCount > state.items.length);
  }

  /// Fetches replies: the first page replaces the preview, later pages follow
  /// `nextCursor`. Replies written in this session are never lost.
  Future<void> loadReplies(
    CommentTarget target,
    String parentId, {
    bool more = false,
  }) async {
    final state = repliesOf(target, parentId);
    if (state == null || state.loading) return;
    if (more && state.nextCursor == null) return;
    final thread = this.thread(target);
    final generation = _generation, epoch = thread._epoch;
    final cursor = more ? state.nextCursor : null;
    state
      ..loading = true
      ..error = null;
    _notify();
    CommentPage? page;
    ApiFailure? failure;
    try {
      page = await _api.replies(parentId, cursor: cursor);
    } on ApiFailure catch (error) {
      failure = error;
    }
    if (_stale(generation) ||
        thread._epoch != epoch ||
        !identical(thread.replies[parentId], state)) {
      return;
    }
    state.loading = false;
    if (page == null) {
      state.error = failure;
    } else {
      final received = _unique(page.items);
      if (more) {
        final known = {for (final reply in state.items) reply.id};
        final fresh = [
          for (final reply in received)
            if (known.add(reply.id)) reply,
        ];
        state.items.addAll(fresh);
        state.nextCursor = fresh.isEmpty || page.nextCursor == cursor
            ? null
            : page.nextCursor;
      } else {
        final ids = {for (final reply in received) reply.id};
        final local = [
          for (final reply in state.items)
            if (!ids.contains(reply.id)) reply,
        ];
        state.items
          ..clear()
          ..addAll(received)
          ..addAll(local);
        state.nextCursor = page.nextCursor;
      }
      state.fetched = true;
    }
    _notify();
  }

  ApiComment? _topLevel(CommentThread thread, String id) {
    for (final comment in thread.comments) {
      if (comment.id == id) return comment;
    }
    return null;
  }

  /// Finds a comment or reply already loaded for [target].
  ApiComment? find(CommentTarget target, String id) {
    final thread = this.thread(target);
    final top = _topLevel(thread, id);
    if (top != null) return top;
    for (final state in thread.replies.values) {
      for (final reply in state.items) {
        if (reply.id == id) return reply;
      }
    }
    return null;
  }

  void _replace(CommentThread thread, ApiComment next) {
    final index = thread.comments.indexWhere((item) => item.id == next.id);
    if (index >= 0) {
      thread.comments[index] = next;
      return;
    }
    for (final state in thread.replies.values) {
      final at = state.items.indexWhere((item) => item.id == next.id);
      if (at >= 0) {
        state.items[at] = next;
        return;
      }
    }
  }

  void _setReplyCount(CommentThread thread, String parentId, int delta) {
    final root = _topLevel(thread, parentId);
    if (root == null) return;
    _replace(
      thread,
      root.copyWith(replyCount: (root.replyCount + delta).clamp(0, 1 << 30)),
    );
  }

  /// Posts a top-level comment. The new comment is shown first; the API does
  /// not document list order, so the next refresh decides its final place.
  Future<ApiComment> post(CommentTarget target, String content) async {
    final key = 'post:${target.key}';
    if (!_busy.add(key)) {
      throw const ApiFailure('Өмнөх сэтгэгдлийг илгээж байна. Түр хүлээнэ үү.');
    }
    final generation = _generation;
    try {
      final created = await _api.create(target: target, content: content);
      if (!_stale(generation)) {
        final thread = this.thread(target);
        if (thread.comments.every((item) => item.id != created.id)) {
          thread.comments.insert(0, created);
        }
        _notify();
      }
      return created;
    } on ApiFailure catch (failure) {
      _showWhatSaved(target, failure, generation);
      rethrow;
    } finally {
      _busy.remove(key);
    }
  }

  /// With no answer (a dropped connection, a 5xx, an unreadable 201) the
  /// comment may be saved anyway. Refreshing the thread lets the viewer see
  /// that before trying again, which would post it twice.
  void _showWhatSaved(
    CommentTarget target,
    ApiFailure failure,
    int generation,
  ) {
    if (failure.outcomeUnknown && !_stale(generation)) {
      unawaited(load(target, silent: true));
    }
  }

  /// Answers [to]. A reply to a reply joins the thread of its top-level
  /// comment and names the person it answers.
  Future<ApiComment> reply(
    CommentTarget target, {
    required ApiComment to,
    required String content,
  }) async {
    final rootId = to.parentId ?? to.id;
    final key = 'reply:$rootId';
    if (!_busy.add(key)) {
      throw const ApiFailure('Өмнөх хариуг илгээж байна. Түр хүлээнэ үү.');
    }
    final generation = _generation;
    try {
      final created = await _api.create(
        target: target,
        content: content,
        parentId: rootId,
        replyToUserId: to.authorId.isEmpty ? null : to.authorId,
      );
      if (!_stale(generation)) {
        final thread = this.thread(target);
        final state = repliesOf(target, rootId);
        if (state != null && state.items.every((r) => r.id != created.id)) {
          state.items.add(created);
          _setReplyCount(thread, rootId, 1);
        }
        _notify();
      }
      return created;
    } on ApiFailure catch (failure) {
      _showWhatSaved(target, failure, generation);
      rethrow;
    } finally {
      _busy.remove(key);
    }
  }

  /// Changes the text of the viewer's own comment.
  Future<ApiComment> edit(
    CommentTarget target,
    ApiComment comment,
    String content,
  ) async {
    // Nothing changed: no request, which would spend a write and move updatedAt.
    if (content.trim() == comment.content.trim()) return comment;
    final key = 'comment:${comment.id}';
    if (!_busy.add(key)) {
      throw const ApiFailure('Энэ сэтгэгдэлд өөр үйлдэл хийгдэж байна.');
    }
    final generation = _generation;
    try {
      final updated = await _api.update(comment.id, content);
      if (!_stale(generation)) {
        final current = find(target, comment.id) ?? comment;
        // The server's copy replaces the text; thread bookkeeping that the
        // response may not repeat (reply preview and count) is kept.
        _replace(
          thread(target),
          current.copyWith(
            content: updated.content,
            updatedAt: updated.updatedAt,
            reactionCount: updated.reactionCount,
            hasHearted: updated.hasHearted,
          ),
        );
        _notify();
      }
      return updated;
    } on ApiFailure catch (failure) {
      _showWhatSaved(target, failure, generation);
      rethrow;
    } finally {
      _busy.remove(key);
    }
  }

  /// Deletes the viewer's own comment. A comment that has replies may be kept
  /// by the server as a deleted placeholder so the thread stays readable; one
  /// without replies disappears.
  Future<void> delete(CommentTarget target, ApiComment comment) async {
    final key = 'comment:${comment.id}';
    if (!_busy.add(key)) {
      throw const ApiFailure('Энэ сэтгэгдэлд өөр үйлдэл хийгдэж байна.');
    }
    final generation = _generation;
    try {
      try {
        await _api.delete(comment.id);
      } on ApiFailure catch (failure) {
        // A 404 means it is gone already (a lost 204 sent again, or removed
        // elsewhere): show that. Any other refusal changed nothing.
        if (!failure.isNotFound) {
          _showWhatSaved(target, failure, generation);
          rethrow;
        }
      }
      if (_stale(generation)) return;
      final thread = this.thread(target);
      final parentId = comment.parentId;
      if (parentId != null) {
        thread.replies[parentId]?.items.removeWhere((r) => r.id == comment.id);
        _setReplyCount(thread, parentId, -1);
        // The server also removes a deleted placeholder once its last reply
        // goes, so the placeholder leaves the screen with it.
        final root = _topLevel(thread, parentId);
        if (root != null && root.isDeleted && root.replyCount == 0) {
          thread.comments.removeWhere((item) => item.id == parentId);
          thread.replies.remove(parentId);
        }
      } else {
        final current = find(target, comment.id) ?? comment;
        if (current.replyCount > 0) {
          _replace(thread, current.copyWith(content: '', isDeleted: true));
        } else {
          thread.comments.removeWhere((item) => item.id == comment.id);
          thread.replies.remove(comment.id);
        }
      }
      _notify();
    } finally {
      _busy.remove(key);
    }
  }

  /// Toggles the viewer's heart on [commentId]. The screen shows the new state
  /// at once, then the server's answer replaces it; a failure restores the old
  /// state. A second tap while one is in flight is ignored.
  ///
  /// When the outcome is unknown (no response) the toggle may have been
  /// applied, so the thread is refreshed rather than the request repeated.
  Future<void> toggleHeart(CommentTarget target, String commentId) async {
    final before = find(target, commentId);
    if (before == null || _hearting.contains(commentId)) return;
    _hearting.add(commentId);
    final generation = _generation;
    final thread = this.thread(target);
    _replace(
      thread,
      before.copyWith(
        hasHearted: !before.hasHearted,
        reactionCount: (before.reactionCount + (before.hasHearted ? -1 : 1))
            .clamp(0, 1 << 30),
      ),
    );
    _notify();
    try {
      final result = await _api.toggleHeart(commentId);
      if (_stale(generation)) return;
      final current = find(target, commentId);
      if (current != null) {
        _replace(
          thread,
          current.copyWith(
            hasHearted: result.hasHearted,
            reactionCount: result.reactionCount,
          ),
        );
      }
    } on ApiFailure catch (error) {
      if (!_stale(generation)) {
        final current = find(target, commentId);
        if (current != null) {
          _replace(
            thread,
            current.copyWith(
              hasHearted: before.hasHearted,
              reactionCount: before.reactionCount,
            ),
          );
        }
        if (error.outcomeUnknown) unawaited(load(target, silent: true));
      }
      rethrow;
    } finally {
      _hearting.remove(commentId);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// `null` selects session-only comments (demo catalog and widget tests).
final commentsServiceProvider = Provider<CommentsService?>((ref) => null);
