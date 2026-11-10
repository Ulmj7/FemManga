abstract final class AuthValidators {
  static bool isValidEmail(String email) {
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.trim());
  }

  /// api-dev takes a trimmed name of 2–50 characters (UTF-16 units, like the
  /// server's own count).
  static const nameMinimum = 2, nameMaximum = 50;

  static bool isValidName(String name) {
    final length = name.trim().length;
    return length >= nameMinimum && length <= nameMaximum;
  }
}
