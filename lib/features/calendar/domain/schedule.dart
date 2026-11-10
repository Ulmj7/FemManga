/// The public part of a series on the release schedule. The schedule never
/// carries chapters, pages or publishing settings.
class ScheduleSeries {
  const ScheduleSeries({
    required this.id,
    required this.title,
    required this.isAdult,
    required this.isAvailable,
    this.thumbnail,
  });

  final String id, title;
  final String? thumbnail;
  final bool isAdult;

  /// `false` announces a series that is not published yet: its detail must not
  /// be opened. `true` does not grant reading; the Reader API checks premium
  /// and age on its own.
  final bool isAvailable;
}

class ScheduleItem {
  const ScheduleItem({
    required this.id,
    required this.series,
    this.description,
  });

  /// The schedule row, not the series: one series can have several rows.
  final String id;
  final String? description;
  final ScheduleSeries series;
}

class ScheduleDay {
  const ScheduleDay(this.date, this.items);

  /// A calendar date in Asia/Ulaanbaatar, held as UTC midnight so the device's
  /// own time zone can never move it to a neighbouring day.
  final DateTime date;
  final List<ScheduleItem> items;
}
