import 'schedule.dart';

/// The range `GET /schedule` accepts for `days`; 7 is also the server default.
const minScheduleDays = 7, maxScheduleDays = 30;

abstract interface class ScheduleRepository {
  /// [days] consecutive dates starting today in Asia/Ulaanbaatar. Items keep
  /// the server's order (`sortOrder`, then id), which the response cannot
  /// reproduce, so callers must not re-sort them.
  Future<List<ScheduleDay>> fetch({int days = minScheduleDays});
}
