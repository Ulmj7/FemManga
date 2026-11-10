/// Rules a new password must meet, as api-dev enforces them (verified live).
/// Only Latin A–Z and a–z count as upper/lower case, so Cyrillic casing must not
/// pass here, and only ASCII 0–9 count as digits. The 8–100 length is counted in
/// UTF-16 units, not code points: 60 emoji are 120 units and are refused.
enum PasswordRequirement {
  minLength,
  uppercase,
  lowercase,
  digit,
  special;

  static const minimumLength = 8;
  static const maximumLength = 100;

  static final _uppercase = RegExp(r'[A-Z]');
  static final _lowercase = RegExp(r'[a-z]');
  static final _digit = RegExp(r'[0-9]');
  static final _special = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);

  bool isMetBy(String password) => switch (this) {
    PasswordRequirement.minLength =>
      password.length >= minimumLength && password.length <= maximumLength,
    PasswordRequirement.uppercase => _uppercase.hasMatch(password),
    PasswordRequirement.lowercase => _lowercase.hasMatch(password),
    PasswordRequirement.digit => _digit.hasMatch(password),
    PasswordRequirement.special => _special.hasMatch(password),
  };
}

abstract final class PasswordPolicy {
  static const requirements = PasswordRequirement.values;

  static int score(String password) =>
      requirements.where((requirement) => requirement.isMetBy(password)).length;

  static bool isValid(String password) =>
      score(password) == requirements.length;
}
