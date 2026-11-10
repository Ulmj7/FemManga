import 'rank_user.dart';

abstract interface class RankRepository {
  Future<List<RankUser>> fetchUsers({int limit = 50});
}
