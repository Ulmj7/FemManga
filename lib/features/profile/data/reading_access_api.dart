import 'package:dio/dio.dart';

import '../../../core/network/api_json.dart';

/// The signed-in reader's active monthly access on the Novelle server.
///
/// Profile details are stored on the device and stay usable offline, so a
/// failed or unexpected answer only hides the access line.
Future<({DateTime until, int? daysLeft})?> fetchReadingAccess(
  Dio client,
) async {
  try {
    final body = apiObject(
      (await client.get<Object?>('user/reading-access')).data,
    );
    if (body['status'] != 'active') return null;
    return (
      until: DateTime.parse(apiString(body, 'until')),
      daysLeft: apiOptionalInt(body['daysLeft']),
    );
  } on DioException {
    return null;
  } on FormatException {
    return null;
  }
}
