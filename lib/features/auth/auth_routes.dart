abstract final class AuthRoutes {
  static const login = '/login';
  static const register = '/register';
  static const forgotPassword = '/forgot-password';
  static const verifyResetCode = '/verify-reset-code';
  static const resetPassword = '/reset-password';

  static String verifyResetCodeLocation(String email) =>
      Uri(path: verifyResetCode, queryParameters: {'email': email}).toString();

  static String resetPasswordLocation(String email) =>
      Uri(path: resetPassword, queryParameters: {'email': email}).toString();
}
