import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class LocalStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class DeviceStorage implements LocalStorage {
  DeviceStorage({String? namespace})
    : _key = namespace == null
          ? 'dolls.prototype.v1'
          : 'dolls.prototype.v1.$namespace';

  final String _key;
  final _storage = const FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
}

class ReadingCheckpoint {
  const ReadingCheckpoint({
    required this.mangaId,
    required this.chapterId,
    required this.pageId,
    required this.pageIndex,
    required this.relativeOffset,
    required this.updatedAt,
    required this.progress,
  });
  final String mangaId, chapterId, pageId;
  final int pageIndex;
  final double relativeOffset, progress;
  final DateTime updatedAt;
  Map<String, Object> toJson() => {
    'manga': mangaId,
    'chapter': chapterId,
    'page': pageId,
    'index': pageIndex,
    'offset': relativeOffset,
    'time': updatedAt.toIso8601String(),
    'progress': progress,
  };
  factory ReadingCheckpoint.fromJson(Map<String, dynamic> j) =>
      ReadingCheckpoint(
        mangaId: j['manga'] as String,
        chapterId: j['chapter'] as String,
        pageId: j['page'] as String,
        pageIndex: j['index'] as int,
        relativeOffset: (j['offset'] as num).toDouble().clamp(0, 1),
        updatedAt: DateTime.parse(j['time'] as String),
        progress: (j['progress'] as num).toDouble().clamp(0, 1),
      );
}

/// Versioned, serialized writes prevent a slower save overwriting a newer action.
class LocalState extends ChangeNotifier {
  LocalState(this.storage);
  final LocalStorage storage;
  final Map<String, DateTime> saved = {}, favourites = {};
  final Map<String, ReadingCheckpoint> history = {};
  final Map<String, Map<String, Object?>> features = {};
  final Map<String, bool> preferences = {
    'chapters': true,
    'replies': true,
    'downloads': true,
    'wifi': true,
    'continuousReader': false,
  };
  final Set<String> offlineChapters = {};
  bool loaded = false;
  String? persistenceError;
  Future<void> _pending = Future.value();
  Future<void> restore() async {
    try {
      final raw = await storage.read();
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final version = j['version'] as int? ?? 1;
        if (version != 1 && version != 2) {
          throw const FormatException('Unsupported schema');
        }
        final s = Map<String, dynamic>.from(j['saved'] as Map);
        final f = Map<String, dynamic>.from(j['favourites'] as Map);
        final h = (j['history'] as List)
            .map(
              (e) => ReadingCheckpoint.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList();
        final parsedSaved = s.map(
          (k, v) => MapEntry(k, DateTime.parse(v as String)),
        );
        final parsedFav = f.map(
          (k, v) => MapEntry(k, DateTime.parse(v as String)),
        );
        saved.addAll(parsedSaved);
        favourites.addAll(parsedFav);
        for (final c in h) {
          history[c.chapterId] = c;
        }
        preferences.addAll(Map<String, bool>.from(j['preferences'] as Map));
        if (version == 1) preferences['continuousReader'] = true;
        offlineChapters.addAll((j['offline'] as List).cast<String>());
        if (j['features'] case final Map rawFeatures) {
          for (final entry in rawFeatures.entries) {
            if (entry.key is String && entry.value is Map) {
              features[entry.key as String] = Map<String, Object?>.from(
                entry.value as Map,
              );
            }
          }
        }
      }
    } catch (_) {
      persistenceError = 'Төхөөрөмжийн хадгалсан төлөвийг сэргээж чадсангүй. Өгөгдлийг дарж бичээгүй.';
    }
    loaded = true;
    notifyListeners();
  }

  ReadingCheckpoint? latest(String mangaId) {
    final items = history.values.where((c) => c.mangaId == mangaId).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items.firstOrNull;
  }

  void toggleSaved(String id) {
    saved.containsKey(id) ? saved.remove(id) : saved[id] = DateTime.now();
    changed();
  }

  void toggleFavourite(String id) {
    favourites.containsKey(id)
        ? favourites.remove(id)
        : favourites[id] = DateTime.now();
    changed();
  }

  final List<void Function(ReadingCheckpoint)> _checkpointListeners = [];

  /// Observes every saved reading position, whichever reader produced it.
  /// Reading history sync is the observer; it runs after the position is stored.
  void addCheckpointListener(void Function(ReadingCheckpoint) listener) =>
      _checkpointListeners.add(listener);

  void removeCheckpointListener(void Function(ReadingCheckpoint) listener) =>
      _checkpointListeners.remove(listener);

  /// Disposal can persist the final position without rebuilding a locked tree.
  void checkpoint(ReadingCheckpoint value, {bool notify = true}) {
    history[value.chapterId] = value;
    if (notify) {
      changed();
    } else if (persistenceError == null) {
      flush();
    }
    for (final listener in List.of(_checkpointListeners)) {
      try {
        listener(value);
      } catch (error, stack) {
        // An observer must never interrupt reading, but a bug must not hide.
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'reading checkpoint',
          ),
        );
      }
    }
  }

  void preference(String key, bool value) {
    preferences[key] = value;
    changed();
  }

  Map<String, Object?> feature(String key) =>
      features[key] ?? const <String, Object?>{};

  void setFeature(
    String key,
    Map<String, Object?> value, {
    bool notify = true,
  }) {
    features[key] = Map.of(value);
    if (notify) {
      changed();
    } else if (persistenceError == null) {
      flush();
    }
  }

  void changed() {
    notifyListeners();
    if (persistenceError == null) {
      flush();
    }
  }

  Future<void> flush() {
    final value = jsonEncode({
      'version': 2,
      'saved': saved.map((k, v) => MapEntry(k, v.toIso8601String())),
      'favourites': favourites.map((k, v) => MapEntry(k, v.toIso8601String())),
      'history': history.values.map((c) => c.toJson()).toList(),
      'preferences': preferences,
      'offline': offlineChapters.toList(),
      'features': features,
    });
    _pending = _pending.then((_) => storage.write(value)).catchError((
      Object _,
    ) {
      persistenceError = 'Өөрчлөлтийг төхөөрөмжид хадгалж чадсангүй.';
      notifyListeners();
    });
    return _pending;
  }
}

final localStateProvider = Provider<LocalState>(
  (ref) => throw UnimplementedError('Override at startup'),
);
