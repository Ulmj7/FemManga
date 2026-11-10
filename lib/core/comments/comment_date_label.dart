/// Relative comment time, or a local calendar date once it is a week old.
String commentDateLabel(DateTime when, DateTime now) {
  final age = now.difference(when);
  if (age.inSeconds < 60) return 'Дөнгөж сая';
  if (age.inMinutes < 60) return '${age.inMinutes} минутын өмнө';
  if (age.inHours < 24) return '${age.inHours} цагийн өмнө';
  if (age.inDays < 7) return '${age.inDays} өдрийн өмнө';
  final local = when.toLocal();
  return '${local.year}.${local.month.toString().padLeft(2, '0')}.'
      '${local.day.toString().padLeft(2, '0')}';
}
