import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/local_state.dart';
import '../../../core/network/api_failure.dart';
import '../data/local_account_repository.dart';
import '../domain/account_profile.dart';
import '../domain/account_repository.dart';

class _BookmarkUser {
  bool merging = false;
  final Map<String, AccountBookmark> confirmed = {};
  final Map<String, ({bool saved, int version})> pending = {};
}

/// Per-account durable intents. Mock state is isolated from live synchronization.
class BookmarksController extends ChangeNotifier {
  BookmarksController(this.repository, this.local) {
    _restore();
  }
  final AccountRepository repository;
  final LocalState local;
  final Map<String, _BookmarkUser> _users = {};
  String? userId, error, _legacyOwner;
  int _epoch = 0, _version = 0;
  bool syncing = false, loaded = false, _disposed = false;
  Future<void>? _sync;
  String get _key => repository is LocalAccountRepository
      ? 'account.bookmarks.mock.v1'
      : 'account.bookmarks.remote.v1';
  bool get isMock => repository.isMock;
  _BookmarkUser? get _user => userId == null ? null : _users[userId!];
  int get pendingCount => _user?.pending.length ?? 0;
  List<AccountBookmark> get items {
    final state = _user;
    if (state == null) return const [];
    final visible = Map<String, AccountBookmark>.of(state.confirmed);
    for (final entry in state.pending.entries) {
      if (entry.value.saved) {
        visible.putIfAbsent(
          entry.key,
          () => AccountBookmark(seriesId: entry.key),
        );
      } else {
        visible.remove(entry.key);
      }
    }
    return visible.values.toList();
  }

  bool contains(String id) => items.any((b) => b.seriesId == id);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _check(int epoch, String owner) {
    if (_disposed || _epoch != epoch || userId != owner) {
      throw const ApiFailure('Нэвтрэх төлөв өөрчлөгдсөн.', statusCode: 401);
    }
  }

  void bind(String? owner) {
    _epoch++;
    userId = owner;
    error = null;
    loaded = false;
    syncing = false;
    _sync = null;
    if (owner != null) {
      final state = _users.putIfAbsent(owner, _BookmarkUser.new);
      // Legacy global lists belong to their first authenticated owner only.
      if (_legacyOwner == null && local.persistenceError == null) {
        _legacyOwner = owner;
        final legacyIds = {
          ...local.saved.keys,
          ...local.favourites.keys,
        }.where(isSeriesUuid).toList();
        state.merging = legacyIds.isNotEmpty;
        for (final id in legacyIds) {
          state.pending[id] = (saved: true, version: ++_version);
        }
        _save();
      }
    }
    _notify();
  }

  Future<void> setSaved(String id, bool saved) async {
    if (!isSeriesUuid(id)) throw const ApiFailure('Манганы ID буруу байна.');
    if (local.persistenceError != null) {
      throw const ApiFailure('Төхөөрөмжид хадгалах боломжгүй байна.');
    }
    final owner = userId, epoch = _epoch, state = _user;
    if (owner == null || state == null) {
      throw const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401);
    }
    state.pending[id] = (saved: saved, version: ++_version);
    _save();
    _notify();
    await local.flush();
    _check(epoch, owner);
    if (local.persistenceError != null) {
      throw const ApiFailure('Хадгалсан төлөвийг төхөөрөмжид бичиж чадсангүй.');
    }
    return synchronize();
  }

  Future<void> synchronize() {
    if (userId == null) return Future.value();
    return _sync ??= _run();
  }

  Future<void> _run() async {
    final epoch = _epoch, owner = userId!, state = _user!;
    syncing = true;
    error = null;
    _notify();
    try {
      if (state.pending.isNotEmpty) {
        if (local.persistenceError != null) {
          throw const ApiFailure('Төхөөрөмжид хадгалах боломжгүй байна.');
        }
        await local.flush();
        _check(epoch, owner);
        if (local.persistenceError != null) {
          throw const ApiFailure(
            'Хадгалсан төлөвийг төхөөрөмжид бичиж чадсангүй.',
          );
        }
      }
      while (true) {
        _check(epoch, owner);
        // Intents may arrive while a previous mutation is in flight.
        // Flush the latest queue before sending any of those mutations.
        if (state.pending.isNotEmpty) {
          if (local.persistenceError != null) {
            throw const ApiFailure('Төхөөрөмжид хадгалах боломжгүй байна.');
          }
          await local.flush();
          _check(epoch, owner);
          if (local.persistenceError != null) {
            throw const ApiFailure(
              'Хадгалсан төлөвийг төхөөрөмжид бичиж чадсангүй.',
            );
          }
        }
        final additions = state.pending.entries
            .where((e) => e.value.saved)
            .take(100)
            .toList();
        if (additions.isNotEmpty) {
          final ids = additions.map((e) => e.key).toList();
          // A single user action uses POST's 200/201 upsert; bulk migration uses sync.
          if (ids.length == 1 && !state.merging) {
            await repository.addBookmark(ids.single);
          } else {
            await repository.syncBookmarks(ids);
          }
          _check(epoch, owner);
          for (final entry in additions) {
            state.confirmed.putIfAbsent(
              entry.key,
              () => AccountBookmark(seriesId: entry.key),
            );
            if (state.pending[entry.key]?.version == entry.value.version) {
              state.pending.remove(entry.key);
            }
          }
          _save();
          _notify();
          continue;
        }
        final deletions = state.pending.entries
            .where((e) => !e.value.saved)
            .toList();
        if (deletions.isNotEmpty) {
          for (final entry in deletions) {
            _check(epoch, owner);
            await repository.removeBookmark(entry.key);
            _check(epoch, owner);
            state.confirmed.remove(entry.key);
            if (state.pending[entry.key]?.version == entry.value.version) {
              state.pending.remove(entry.key);
            }
            _save();
            _notify();
          }
          continue;
        }
        state.merging = false;
        final list = await repository.fetchBookmarks();
        _check(epoch, owner);
        state.confirmed
          ..clear()
          ..addEntries(list.map((b) => MapEntry(b.seriesId, b)));
        loaded = true;
        _save();
        _notify();
        if (state.pending.isEmpty) break;
      }
    } catch (e) {
      if (!_disposed && epoch == _epoch) {
        error = ApiFailure.from(e).message;
        _notify();
      }
      throw ApiFailure.from(e);
    } finally {
      if (!_disposed && epoch == _epoch) {
        syncing = false;
        _sync = null;
        _notify();
      }
    }
  }

  void _restore() {
    final raw = local.feature(_key);
    _legacyOwner = raw['legacyOwner'] as String?;
    final users = raw['users'];
    if (users is! Map) return;
    for (final entry in users.entries) {
      if (entry.key is! String || entry.value is! Map) continue;
      final json = entry.value as Map, state = _BookmarkUser();
      state.merging = json['merging'] == true;
      for (final row
          in json['confirmed'] is List ? json['confirmed'] as List : const []) {
        try {
          final item = AccountBookmark.fromJson(row);
          state.confirmed[item.seriesId] = item;
        } catch (_) {}
      }
      final pending = json['pending'];
      if (pending is Map) {
        for (final item in pending.entries) {
          if (item.key is String &&
              isSeriesUuid(item.key as String) &&
              item.value is bool) {
            state.pending[item.key as String] = (
              saved: item.value as bool,
              version: ++_version,
            );
          }
        }
      }
      _users[entry.key as String] = state;
    }
  }

  void _save() {
    local.setFeature(_key, {
      'legacyOwner': _legacyOwner,
      'users': {
        for (final entry in _users.entries)
          entry.key: {
            'confirmed': entry.value.confirmed.values
                .map((b) => b.toJson())
                .toList(),
            'merging': entry.value.merging,
            'pending': {
              for (final intent in entry.value.pending.entries)
                intent.key: intent.value.saved,
            },
          },
      },
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}

final bookmarksControllerProvider = Provider<BookmarksController?>(
  (ref) => null,
);

final bookmarkedIdsProvider = Provider<Set<String>?>((ref) {
  final controller = ref.watch(bookmarksControllerProvider);
  if (controller == null) return null;
  void changed() => ref.invalidateSelf();
  controller.addListener(changed);
  ref.onDispose(() => controller.removeListener(changed));
  return controller.items.map((b) => b.seriesId).toSet();
});
