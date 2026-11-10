import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/home_feed_data.dart';
import '../../../core/network/api_failure.dart';
import '../data/api_home_comments_repository.dart';

class HomeCommentsController extends ChangeNotifier {
  HomeCommentsController(this.repository);
  final ApiHomeCommentsRepository repository;
  List<ReaderNote> items = const [];
  String? nextCursor, error, moreError;
  bool loading = false, loadingMore = false, _disposed = false;
  bool _restartOnRetry = false;
  int _generation = 0;
  final _requestedCursors = <String>{};
  Future<void>? _refreshRequest;

  bool get hasMore => nextCursor != null;

  Future<void> retry() =>
      error != null || _restartOnRetry ? refresh() : loadMore();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() {
    final pending = _refreshRequest;
    if (pending != null) return pending;
    final generation = ++_generation;
    loading = true;
    loadingMore = false;
    error = moreError = null;
    _restartOnRetry = false;
    _notify();
    late final Future<void> request;
    request = _read(generation).whenComplete(() {
      if (identical(_refreshRequest, request)) _refreshRequest = null;
    });
    return _refreshRequest = request;
  }

  Future<void> loadMore() {
    if (loading || loadingMore || !hasMore) return Future.value();
    loadingMore = true;
    moreError = null;
    _notify();
    return _read(_generation, cursor: nextCursor);
  }

  Future<void> _read(int generation, {String? cursor}) async {
    try {
      final page = await repository.fetch(cursor: cursor);
      if (_disposed || generation != _generation) return;
      if (cursor != null &&
          (page.nextCursor == cursor ||
              _requestedCursors.contains(page.nextCursor))) {
        throw const FormatException('Home comments cursor made no progress');
      }
      final seen = cursor == null
          ? <String>{}
          : items.map((item) => item.id).toSet();
      items = [
        if (cursor != null) ...items,
        for (final item in page.items)
          if (seen.add(item.id)) item,
      ];
      nextCursor = page.nextCursor;
      if (cursor == null) {
        _requestedCursors.clear();
      } else {
        _requestedCursors.add(cursor);
      }
    } catch (failure) {
      if (_disposed || generation != _generation) return;
      final rejection = ApiFailure.from(
        failure,
        messages: ApiMessages.comments,
      );
      if (cursor == null) {
        error = rejection.message;
      } else {
        moreError = rejection.message;
        // A removed cursor comment stays invalid until the selection restarts.
        _restartOnRetry = rejection.statusCode == 400;
      }
    } finally {
      if (!_disposed && generation == _generation) {
        loading = loadingMore = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// The bundled demo keeps its notes. Bootstrap supplies the public API only
/// for the live catalog; public comments have no account-specific state.
final homeCommentsRepositoryProvider = Provider<ApiHomeCommentsRepository?>(
  (ref) => null,
);

final homeCommentsControllerProvider =
    Provider.autoDispose<HomeCommentsController?>((ref) {
      final repository = ref.watch(homeCommentsRepositoryProvider);
      if (repository == null) return null;
      final controller = HomeCommentsController(repository);
      ref.onDispose(controller.dispose);
      unawaited(controller.refresh());
      return controller;
    });
