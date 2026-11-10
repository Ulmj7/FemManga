import 'package:dio/dio.dart';

import '../domain/auth_failure.dart';
import '../domain/mobile_auth.dart';

/// This client has no bearer interceptor: these endpoints use their JSON body.
class MobileAuthApi {
  MobileAuthApi(this.dio);
  final Dio dio;

  Future<Object?> _post(
    String action,
    Map<String, dynamic> body, {
    Set<int> status = const {200},
  }) async {
    try {
      final response = await dio.post<Object?>(
        'auth/mobile/$action',
        data: body,
      );
      if (!status.contains(response.statusCode)) throw AuthFailure.protocol;
      return response.data;
    } catch (error) {
      throw AuthFailure.from(error);
    }
  }

  Future<Object?> signIn({
    required String email,
    required String password,
    required String deviceId,
    required MobilePlatform platform,
  }) => _post('signin', {
    'email': email,
    'password': password,
    'deviceId': deviceId,
    'platform': platform.apiValue,
  });

  Future<Object?> signUp({
    required String email,
    required String password,
    required String name,
    required String deviceId,
    required MobilePlatform platform,
  }) => _post(
    'signup',
    {
      'email': email,
      'password': password,
      'name': name,
      'deviceId': deviceId,
      'platform': platform.apiValue,
    },
    status: const {201},
  );

  /// 200 is an existing user, 201 a new one. Only these three fields are sent:
  /// `deviceName` and `appVersion` are optional, and the server rejects a null.
  Future<Object?> google({
    required String idToken,
    required String deviceId,
    required MobilePlatform platform,
  }) => _post(
    'google',
    {'idToken': idToken, 'deviceId': deviceId, 'platform': platform.apiValue},
    status: const {200, 201},
  );

  Future<Object?> refresh(String refreshToken) =>
      _post('refresh', {'refreshToken': refreshToken});

  Future<void> logout(String refreshToken) async {
    await _post('logout', {'refreshToken': refreshToken}, status: const {204});
  }

  Future<String> forgotPassword(String email) async {
    final json = authJsonObject(
      await _post('forgot-password', {'email': email}),
    );
    return authJsonString(json, 'challengeId');
  }

  Future<({String token, int expiresIn})> verifyResetCode(
    String challengeId,
    String code,
  ) async {
    final json = authJsonObject(
      await _post('verify-reset-code', {
        'challengeId': challengeId,
        'code': code,
      }),
    );
    final seconds = json['expiresIn'];
    if (seconds is! int || seconds <= 0) throw AuthFailure.protocol;
    return (token: authJsonString(json, 'resetToken'), expiresIn: seconds);
  }

  Future<void> resetPassword({
    required String resetToken,
    required String password,
    required String confirmPassword,
  }) async {
    await _post('reset-password', {
      'resetToken': resetToken,
      'password': password,
      'confirmPassword': confirmPassword,
    });
  }
}
