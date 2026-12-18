import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/mock_rank_data.dart';
import '../domain/rank_user.dart';
import '../domain/rank_repository.dart';

final rankUsersProvider = Provider<List<RankUser>>((ref) => MockRankData.users);

final rankCurrentUserProvider = Provider<RankUser>((ref) => RankUser.guest);

final rankRepositoryProvider = Provider<RankRepository?>((ref) => null);
final rankAccountIdProvider = Provider<String?>((ref) => null);
final rankLimitProvider = Provider<int>((ref) => 50);
final remoteRankUsersProvider = FutureProvider.autoDispose<List<RankUser>>(
  (ref) => ref
      .watch(rankRepositoryProvider)!
      .fetchUsers(limit: ref.watch(rankLimitProvider)),
  retry: (_, _) => null,
);

/// Whether the Rank tab shows the manhwa ranking instead of readers.
final rankShowsManhwaProvider = Provider<bool>((ref) => false);

final rankOwnAccountProvider = Provider<RankUser?>((ref) => null);
