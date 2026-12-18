/// Tabs of the series detail page, left to right.
///
/// Reorder the values to reorder the tab bar. Each tab's content is built in
/// `MangaDetailScreen` (Ctrl+click the widget: DetailsTab, ChaptersTab, ...).
enum DetailTab {
  details('Үргэлжлүүлэх'),
  chapters('Бүлгүүд'),
  information('Мэдээлэл'),
  comments('Сэтгэгдэл');

  const DetailTab(this.label);

  final String label;
}
