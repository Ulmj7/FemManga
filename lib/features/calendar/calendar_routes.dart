enum CalendarSection {
  all,
  schedule,
  recommended,
  newReleases,
  latestChapters,
  completed;

  static CalendarSection fromQuery(String? value) =>
      values.firstWhere((section) => section.name == value, orElse: () => all);
}

abstract final class CalendarRoutes {
  static const calendar = '/calendar';

  static String location([CalendarSection section = CalendarSection.all]) =>
      Uri(
        path: calendar,
        queryParameters: {'section': section.name},
      ).toString();
}
