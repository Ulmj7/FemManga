import 'package:dio/dio.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/api_json.dart';
import '../domain/schedule.dart';
import '../domain/schedule_repository.dart';

/// `GET /schedule?days=N`. The endpoint is public and ignores a bearer, so it
/// takes a client without credentials. The server answers 400 to an empty or
/// malformed `days`, a value outside 7–30 and any other query key, so the
/// request is built here and nowhere else.
class ApiScheduleRepository implements ScheduleRepository {
  ApiScheduleRepository(this.client);
  final Dio client;

  @override
  Future<List<ScheduleDay>> fetch({int days = minScheduleDays}) async {
    if (days < minScheduleDays || days > maxScheduleDays) {
      throw ApiFailure(
        'Хуваарийн өдрийн тоо $minScheduleDays–$maxScheduleDays байна.',
      );
    }
    final response = await sendApi(
      client,
      'GET',
      'schedule',
      query: {'days': days},
      messages: ApiMessages.schedule,
    );
    try {
      return _days(response.data, days);
    } on FormatException catch (error) {
      throw ApiFailure.from(error, messages: ApiMessages.schedule);
    }
  }
}

/// The envelope is strict: a wrong date, count or order means the response is
/// not the documented one. Rows are not: one the screen cannot show is dropped
/// so it cannot blank the whole schedule.
List<ScheduleDay> _days(Object? body, int days) {
  final json = apiObject(body);
  final from = _date(json['from']), to = _date(json['to']);
  final rows = apiList(json['days']);
  if (rows.length != days || to.difference(from).inDays != days - 1) {
    throw const FormatException('Unexpected schedule range');
  }
  final result = <ScheduleDay>[];
  for (final row in rows) {
    final day = apiObject(row);
    final date = _date(day['date']);
    // Consecutive from `from`, which also pins the last day to `to`.
    if (date != from.add(Duration(days: result.length))) {
      throw const FormatException('Schedule days out of order');
    }
    result.add(
      ScheduleDay(date, [
        for (final item in apiList(day['items'])) ?_item(item),
      ]),
    );
  }
  return result;
}

final _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// A `YYYY-MM-DD` calendar date. `DateTime.utc` rolls `02-31` over into March,
/// so the parts are compared back.
DateTime _date(Object? value) {
  final match = value is String ? _datePattern.firstMatch(value) : null;
  if (match == null) throw const FormatException('Invalid schedule date');
  final month = int.parse(match[2]!), day = int.parse(match[3]!);
  final date = DateTime.utc(int.parse(match[1]!), month, day);
  if (date.month != month || date.day != day) {
    throw const FormatException('Invalid schedule date');
  }
  return date;
}

ScheduleItem? _item(Object? value) {
  if (value is! Map || value['series'] is! Map) return null;
  final series = value['series'] as Map;
  final id = apiOptionalString(value['id']);
  final seriesId = apiOptionalString(series['id']);
  final title = apiOptionalString(series['title']);
  final isAdult = series['isAdult'], isAvailable = series['isAvailable'];
  if (id == null ||
      seriesId == null ||
      title == null ||
      isAdult is! bool ||
      isAvailable is! bool) {
    return null;
  }
  return ScheduleItem(
    id: id,
    description: apiOptionalString(value['description'])?.trim(),
    series: ScheduleSeries(
      id: seriesId,
      title: title,
      thumbnail: apiImageUrl(series['thumbnail']),
      isAdult: isAdult,
      isAvailable: isAvailable,
    ),
  );
}
