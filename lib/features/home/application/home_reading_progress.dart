import '../../../core/local_state.dart';

const _historyKey = 'home.reading-by-account.v1';

String _accountKey(String accountId) => '$_historyKey.$accountId';

void recordHomeProgress(
  LocalState state,
  String accountId,
  ReadingCheckpoint checkpoint,
) {
  final key = _accountKey(accountId);
  final history = {...state.feature(key)};
  history[checkpoint.mangaId] = checkpoint.toJson();
  state.setFeature(key, history, notify: false);
}

Iterable<ReadingCheckpoint> homeProgress(
  LocalState state,
  String? accountId,
) sync* {
  if (accountId == null) return;
  for (final row in state.feature(_accountKey(accountId)).values) {
    if (row is Map) {
      yield ReadingCheckpoint.fromJson(Map<String, dynamic>.from(row));
    }
  }
}
