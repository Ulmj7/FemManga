import 'package:dio/dio.dart';

import '../../../core/network/api_json.dart';

/// What the Novelle server allows the signed-in reader: an active monthly
/// pass ([until] is null without one) and whether Admin approved them as an
/// adult, which decides if 18+ manhwa is sent to them at all.
typedef ReadingAccess = ({DateTime? until, int? daysLeft, bool adult});

/// Profile details are stored on the device and stay usable offline, so a
/// failed or unexpected answer returns null and the caller keeps what it knew.
Future<ReadingAccess?> fetchReadingAccess(Dio client) async {
  try {
    final body = apiObject(
      (await client.get<Object?>('user/reading-access')).data,
    );
    final active = body['status'] == 'active';
    return (
      until: active ? DateTime.parse(apiString(body, 'until')) : null,
      daysLeft: active ? apiOptionalInt(body['daysLeft']) : null,
      adult: body['adult'] == true,
    );
  } on DioException {
    return null;
  } on FormatException {
    return null;
  }
}
