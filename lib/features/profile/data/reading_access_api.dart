import 'package:dio/dio.dart';

import '../../../core/network/api_json.dart';
import '../domain/account_profile.dart';

/// What the Novelle server allows the signed-in reader: an active monthly
/// pass ([until] is null without one) and whether Admin approved them as an
/// adult, which decides if 18+ manhwa is sent to them at all.
typedef ReadingAccess = ({
  DateTime? until,
  int? daysLeft,
  bool adult,
  AdultVerification? verification,
});

ReadingAccess _access(Object? value) {
  final body = apiObject(value);
  final active = body['status'] == 'active';
  return (
    until: active ? DateTime.parse(apiString(body, 'until')) : null,
    daysLeft: active ? apiOptionalInt(body['daysLeft']) : null,
    adult: body['adult'] == true,
    verification: switch (body['adultVerification']) {
      'none' => AdultVerification.none,
      'pending' => AdultVerification.pending,
      'declined' => AdultVerification.declined,
      'approved' => AdultVerification.approved,
      _ => null,
    },
  );
}

/// Profile details are stored on the device and stay usable offline, so a
/// failed or unexpected answer returns null and the caller keeps what it knew.
Future<ReadingAccess?> fetchReadingAccess(Dio client) async {
  try {
    return _access((await client.get<Object?>('user/reading-access')).data);
  } on DioException {
    return null;
  } on FormatException {
    return null;
  }
}

Future<ReadingAccess> submitAdultVerification(Dio client) async =>
    _access((await client.post<Object?>('user/adult-verification')).data);
