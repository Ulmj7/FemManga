import 'community_harness.dart';

const homeCommentA = '55555555-5555-4555-8555-555555555555';
const homeCommentB = '66666666-6666-4666-8666-666666666666';
const homeCommentC = '77777777-7777-4777-8777-777777777777';

/// The documented home projection, which differs from a full thread comment.
Map<String, dynamic> homeCommentJson({
  String id = homeCommentA,
  bool episode = false,
  String seriesId = ApiHarness.seriesA,
  String title = 'Сонгосон манга',
  String content = 'Сонгосон сэтгэгдэл',
}) => {
  'id': id,
  'content': content,
  'createdAt': '2026-10-25T18:43:51.352Z',
  'targetType': episode ? 'EPISODE' : 'SERIES',
  'targetId': episode ? ApiHarness.episodeA : seriesId,
  'user': {
    'id': '99999999-9999-4999-8999-999999999999',
    'name': 'Сонгосон уншигч',
    'avatar': null,
  },
  'series': {'id': seriesId, 'title': title, 'posterImage': null},
};
