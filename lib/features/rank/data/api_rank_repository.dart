import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../domain/rank_repository.dart';
import '../domain/rank_user.dart';

class ApiRankRepository implements RankRepository {
  ApiRankRepository(this.client);
  final Dio client;

  @override
  Future<List<RankUser>> fetchUsers({int limit = 50}) async {
    if (limit < 1 || limit > 100) {
      throw const ApiFailure('Эрэмбийн limit 1–100 байна.');
    }
    try {
      final response = await client.get<Object?>(
        'ranking',
        queryParameters: {'limit': limit},
      );
      final body = response.data;
      if (response.statusCode != 200 ||
          body is! Map ||
          body['success'] != true ||
          body['data'] is! List) {
        throw const FormatException('Invalid ranking envelope');
      }
      final users = <RankUser>[];
      final ids = <String>{}, ranks = <int>{};
      for (final value in body['data'] as List) {
        if (value is! Map ||
            value['id'] is! String ||
            (value['id'] as String).isEmpty ||
            value['name'] is! String ||
            (value['name'] as String).trim().isEmpty ||
            value['rank'] is! int ||
            (value['rank'] as int) < 1 ||
            value['level'] is! int ||
            (value['level'] as int) < 0 ||
            value['points'] is! num ||
            !(value['points'] as num).isFinite ||
            (value['points'] as num) < 0) {
          throw const FormatException('Invalid ranking row');
        }
        final id = value['id'] as String, rank = value['rank'] as int;
        if (!ids.add(id) || !ranks.add(rank)) {
          throw const FormatException('Duplicate ranking identity');
        }
        final avatar = value['avatar'];
        final uri = avatar is String ? Uri.tryParse(avatar) : null;
        final image =
            uri != null &&
                const {'http', 'https'}.contains(uri.scheme) &&
                uri.host.isNotEmpty
            ? avatar as String
            : '';
        users.add(
          RankUser(
            id: id,
            name: value['name'] as String,
            points: (value['points'] as num).toDouble(),
            level: value['level'] as int,
            rank: rank,
            avatarAsset: image,
          ),
        );
      }
      users.sort((a, b) => a.rank!.compareTo(b.rank!));
      return List.unmodifiable(users);
    } catch (error) {
      throw ApiFailure.from(error);
    }
  }
}
