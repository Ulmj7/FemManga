/// Formats Mongolian tugrik prices: `45000` → `45,000₮`.
String tugrik(int amount) {
  final digits = amount.toString();
  final grouped = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) grouped.write(',');
    grouped.write(digits[index]);
  }
  return '$grouped₮';
}
