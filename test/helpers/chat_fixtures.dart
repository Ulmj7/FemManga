import 'community_harness.dart';

// Fixtures for the `/chat` endpoints.
//
// Unlike the comment fixtures, these were NOT observed on the staging API:
// every chat endpoint needs a Premium or staff account. What the API reference
// documents is used as written (a `{status, data}` envelope, room `id` and
// `thumbnail`, `memberCount`, and message `id`, `content`, `createdAt`, `user`,
// `replyTo`, plus `data.messages` / `data.nextCursor`). The inside of `user`
// and `replyTo` is documented only as "an object"; `user` follows the comment
// fixtures' `{id, name, avatar}`, and `replyTo` is a `{id, content, user}`
// summary. The parsers treat everything beyond the documented fields as
// optional.

const globalRoom = 'global';

/// A message id in UUID form, as the API requires for delete and reply.
String messageId(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

Map<String, dynamic> roomJson({
  String id = ApiHarness.seriesA,
  String? title,
  String? thumbnail,
  int? memberCount,
}) => {
  'id': id,
  'title': ?title,
  'thumbnail': ?thumbnail,
  'memberCount': ?memberCount,
};

Map<String, dynamic> chatMessageJson({
  int n = 1,
  String content = 'Сайн уу',
  String userId = 'user-a',
  String userName = 'Тест',
  String? avatar,
  DateTime? at,
  Map<String, dynamic>? replyTo,
}) => {
  'id': messageId(n),
  'content': content,
  'createdAt': (at ?? DateTime.utc(2026, 10, 24, 8, n)).toIso8601String(),
  'user': {'id': userId, 'name': userName, 'avatar': avatar},
  'replyTo': replyTo,
};

Map<String, dynamic> messagesData(
  List<Map<String, dynamic>> messages, {
  String? nextCursor,
}) => {'messages': messages, 'nextCursor': nextCursor};
