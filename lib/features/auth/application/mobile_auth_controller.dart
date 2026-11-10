import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../auth_validators.dart';
import '../data/mobile_auth_api.dart';
import '../data/mobile_auth_store.dart';
import '../domain/auth_failure.dart';
import '../domain/mobile_auth.dart';
import '../domain/password_policy.dart';

class _ResetChallenge {
  const _ResetChallenge(this.email, this.id, this.expiresAt);
  final String email, id;
  final DateTime expiresAt;
}

/// Owns a real mobile session. Revisions guard async writes so an old refresh
/// or /me response cannot resurrect an account after logout or another login.
class MobileAuthController extends ChangeNotifier implements ApiTokenSource {
  MobileAuthController({
    required this.api,
    required this.store,
    required this.client,
    required this.platform,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    authenticateApiDio(client, this);
  }

  final MobileAuthApi api;
  final MobileAuthStore store;
  final Dio client;
  final MobilePlatform? platform;
  final DateTime Function() _now;
  AuthCredentials? _credentials;
  Future<AuthCredentials>? _refreshing;
  Future<void>? _loggingOut;
  Future<void> _commits = Future<void>.value();
  bool _authenticating = false, _disposed = false;
  int _revision = 0, _resetRevision = 0;
  _ResetChallenge? _challenge;
  String? _resetToken;
  DateTime? _resetExpiresAt;

  @override
  String? get accountId => _credentials?.user.id;
  int get sessionVersion => _revision;
  AuthUser? get user => _credentials?.user;
  @override
  bool get authenticated => _credentials != null;
  bool get loggingOut => _loggingOut != null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _checkRevision(int revision) {
    if (_disposed || revision != _revision) throw AuthFailure.expired;
  }

  Future<void> _serializeCommit(Future<void> Function() action) {
    final operation = _commits.then((_) => action());
    _commits = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _commit(
    AuthCredentials credentials,
    int revision, {
    bool userOnly = false,
  }) => _serializeCommit(() async {
    _checkRevision(revision);
    // A /me response updates identity without overwriting a pair rotated while
    // that response was in flight or waiting for secure storage.
    final next = userOnly
        ? _credentials?.withUser(credentials.user)
        : credentials;
    if (next == null || !next.refreshExpiresAt.isAfter(_now())) {
      throw AuthFailure.expired;
    }
    await store.saveSession(next);
    _checkRevision(revision);
    _credentials = next;
    _notify();
  });

  Future<void> _clear() {
    _revision++;
    _credentials = null;
    _notify();
    return _serializeCommit(() => store.saveSession(null));
  }

  /// An unavailable /me can retain a valid cached account for offline use.
  /// An expired or rejected refresh always clears the session instead.
  Future<void> restore() async {
    final revision = ++_revision;
    try {
      final credentials = await store.readSession();
      _checkRevision(revision);
      if (credentials == null) return;
      if (!credentials.refreshExpiresAt.isAfter(_now())) {
        await _clear();
        return;
      }
      _credentials = credentials;
      _notify();
      await loadCurrentUser();
    } on FormatException {
      if (!_disposed && revision == _revision) {
        try {
          await _clear();
        } on AuthFailure {
          // Authentication stays closed even if damaged storage cannot be deleted.
        }
      }
    } catch (_) {
      // No fabricated login or plaintext fallback if secure storage is unavailable.
    }
  }

  Future<void> signIn(String email, String password) =>
      _authenticate(email: email, password: password);

  Future<void> signUp(String name, String email, String password) =>
      _authenticate(email: email, password: password, name: name);

  /// [idToken] is a fresh ID token from the native Google SDK. The server takes
  /// each token once (409 `GOOGLE_TOKEN_REUSED`), so a failed attempt is never
  /// retried here: the caller asks the SDK for a new token.
  Future<void> signInWithGoogle(String idToken) async {
    final devicePlatform = _availablePlatform();
    if (idToken.trim().isEmpty) {
      throw const AuthFailure(
        'Google-ээс нэвтрэх токен авч чадсангүй. Дахин оролдоно уу.',
      );
    }
    await _startSession(
      (deviceId) => api.google(
        idToken: idToken,
        deviceId: deviceId,
        platform: devicePlatform,
      ),
    );
  }

  /// `POST /auth/mobile/google/link`: adds a Google identity to the signed-in
  /// account. The server wants the account's current password next to a fresh
  /// [idToken] (taken once, like at sign-in) and answers an empty 204: no new
  /// session, nothing to parse, nothing stored.
  Future<void> linkGoogle({
    required String idToken,
    required String currentPassword,
  }) async {
    if (idToken.trim().isEmpty || currentPassword.isEmpty) {
      throw const AuthFailure(
        'Google токен болон одоогийн нууц үгээ шалгана уу.',
      );
    }
    try {
      final response = await client.post<Object?>(
        'auth/mobile/google/link',
        data: {'idToken': idToken, 'currentPassword': currentPassword},
        options: Options(
          extra: {
            // A wrong password may come back as a 401, which must not end the
            // session. shortcut: that also means no retry for a token the
            // server rejects but the clock still accepts; the next ordinary
            // request refreshes it. Upgrade if linking is offered from a
            // screen that stays open for long.
            apiKeepSessionOn401Key: true,
            apiExpectedUserKey: ?accountId,
          },
        ),
      );
      if (response.statusCode != 204) throw AuthFailure.protocol;
    } catch (error) {
      throw AuthFailure.from(error);
    }
  }

  Future<void> _authenticate({
    required String email,
    required String password,
    String? name,
  }) async {
    final devicePlatform = _availablePlatform();
    if (!AuthValidators.isValidEmail(email) || password.isEmpty) {
      throw const AuthFailure('Имэйл болон нууц үгээ шалгана уу.');
    }
    if (name != null &&
        (!AuthValidators.isValidName(name) ||
            !PasswordPolicy.isValid(password))) {
      throw const AuthFailure('Нэр болон нууц үгийн шаардлагыг шалгана уу.');
    }
    await _startSession(
      (deviceId) => name == null
          ? api.signIn(
              email: email.trim(),
              password: password,
              deviceId: deviceId,
              platform: devicePlatform,
            )
          : api.signUp(
              email: email.trim(),
              password: password,
              name: name.trim(),
              deviceId: deviceId,
              platform: devicePlatform,
            ),
    );
  }

  /// Refuses a second sign-in while one runs, and a platform the API has no
  /// value for (browser, desktop).
  MobilePlatform _availablePlatform() {
    if (_authenticating || loggingOut) {
      throw const AuthFailure('Хүсэлт боловсруулж байна. Түр хүлээнэ үү.');
    }
    final devicePlatform = platform;
    if (devicePlatform == null) {
      throw const AuthFailure(
        'Энэ нэвтрэлтийг Android эсвэл iOS апп-аас ашиглана уу.',
        code: 'UNSUPPORTED_PLATFORM',
      );
    }
    return devicePlatform;
  }

  /// Every way of signing in ends here: one request, one committed pair.
  Future<void> _startSession(
    Future<Object?> Function(String deviceId) request,
  ) async {
    _authenticating = true;
    final revision = ++_revision;
    _refreshing = null;
    try {
      final deviceId = await store.deviceId();
      _checkRevision(revision);
      final response = await request(deviceId);
      await _commit(AuthCredentials.fromResponse(response, _now()), revision);
      _forgetRecovery();
    } catch (error) {
      throw AuthFailure.from(error);
    } finally {
      _authenticating = false;
    }
  }

  @override
  Future<String> readAccessToken() async {
    if (loggingOut) throw const AuthFailure('Бүртгэлээс гарч байна.');
    final current = _credentials;
    if (current == null) throw AuthFailure.expired;
    if (!current.refreshExpiresAt.isAfter(_now())) {
      await _clear();
      throw AuthFailure.expired;
    }
    if (current.accessExpiresAt.isAfter(
      _now().add(const Duration(seconds: 30)),
    )) {
      return current.accessToken;
    }
    return (await _refresh()).accessToken;
  }

  @override
  Future<String> refreshAccessToken(String rejectedToken) async {
    if (loggingOut) throw const AuthFailure('Бүртгэлээс гарч байна.');
    final current = _credentials;
    if (current == null) throw AuthFailure.expired;
    // A late 401 for the previous token must not rotate the new pair again.
    if (current.accessToken != rejectedToken) return current.accessToken;
    return (await _refresh()).accessToken;
  }

  Future<AuthCredentials> _refresh() {
    final pending = _refreshing;
    if (pending != null) return pending;
    final current = _credentials;
    if (current == null) return Future.error(AuthFailure.expired);
    final revision = _revision;
    late final Future<AuthCredentials> operation;
    operation = _performRefresh(current, revision).whenComplete(() {
      if (identical(_refreshing, operation)) _refreshing = null;
    });
    _refreshing = operation;
    return operation;
  }

  Future<AuthCredentials> _performRefresh(
    AuthCredentials current,
    int revision,
  ) async {
    var outage = false;
    try {
      if (!current.refreshExpiresAt.isAfter(_now())) throw AuthFailure.expired;
      final Object? body;
      try {
        body = await api.refresh(current.refreshToken);
      } on AuthFailure catch (failure) {
        // Only the two refusals the contract documents, 400 and 401, judge the
        // token. No answer, a 5xx, a 429 and any other 4xx (a 403 from the
        // edge, a 404 from a bad deploy) say nothing about it: signing everyone
        // out for one of those would punish an offline launch or our own
        // mistake, and a dead token gets its 401 on the next try anyway.
        outage = !(failure.isBadRequest || failure.isUnauthorized);
        rethrow;
      }
      final next = AuthCredentials.fromResponse(body, _now());
      if (next.user.id != current.user.id) throw AuthFailure.protocol;
      await _commit(next, revision);
      return next;
    } catch (error) {
      if (!outage && !_disposed && revision == _revision) await _clear();
      throw AuthFailure.from(error);
    }
  }

  @override
  Future<void> rejectAccessToken(String rejectedToken) async {
    if (!_authenticating && _credentials?.accessToken == rejectedToken) {
      await _clear();
    }
  }

  Future<AuthUser> loadCurrentUser() async {
    final revision = _revision;
    try {
      final response = await client.get<Object?>('auth/mobile/me');
      final user = AuthUser.fromJson(response.data);
      _checkRevision(revision);
      final current = _credentials;
      if (current == null || user.id != current.user.id) {
        throw AuthFailure.protocol;
      }
      await _commit(current.withUser(user), revision, userOnly: true);
      return user;
    } catch (error) {
      throw AuthFailure.from(error);
    }
  }

  Future<void> logout() {
    final pending = _loggingOut;
    if (pending != null) return pending;
    late final Future<void> operation;
    operation = _logout().whenComplete(() {
      if (identical(_loggingOut, operation)) {
        _loggingOut = null;
        _notify();
      }
    });
    _loggingOut = operation;
    _notify();
    return operation;
  }

  Future<void> _logout() async {
    final refresh = _refreshing;
    if (refresh != null) {
      try {
        await refresh;
      } catch (_) {
        if (_credentials == null) return;
      }
    }
    final current = _credentials;
    if (current == null) return;
    final revision = _revision;
    try {
      await api.logout(current.refreshToken);
    } catch (error) {
      final failure = AuthFailure.from(error);
      if (failure.statusCode != 401) throw failure;
    }
    _checkRevision(revision);
    _forgetRecovery();
    await _clear();
  }

  bool hasResetChallenge(String email) =>
      _challenge?.email == email.trim().toLowerCase();

  Duration resetCodeRemaining(String email) {
    final challenge = _challenge;
    if (challenge == null || !hasResetChallenge(email)) return Duration.zero;
    final remaining = challenge.expiresAt.difference(_now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool canResetPassword(String email) =>
      hasResetChallenge(email) &&
      _resetToken != null &&
      (_resetExpiresAt?.isAfter(_now()) ?? false);

  void _forgetRecovery() {
    _resetRevision++;
    _challenge = null;
    _resetToken = null;
    _resetExpiresAt = null;
  }

  Future<void> requestPasswordReset(String email) async {
    if (!AuthValidators.isValidEmail(email)) {
      throw const AuthFailure('Зөв имэйл хаяг оруулна уу.');
    }
    _forgetRecovery();
    final revision = _resetRevision;
    final started = _now();
    try {
      final id = await api.forgotPassword(email.trim());
      if (_disposed || revision != _resetRevision) throw AuthFailure.expired;
      _challenge = _ResetChallenge(
        email.trim().toLowerCase(),
        id,
        started.add(const Duration(minutes: 10)),
      );
    } catch (error) {
      throw AuthFailure.from(error);
    }
  }

  Future<bool> verifyResetCode(String email, String code) async {
    final challenge = _challenge;
    if (challenge == null ||
        !hasResetChallenge(email) ||
        !challenge.expiresAt.isAfter(_now())) {
      throw const AuthFailure('Кодын хугацаа дууссан. Шинэ код авна уу.');
    }
    if (!RegExp(r'^[0-9]{4}$').hasMatch(code)) {
      throw const AuthFailure('Кодын 4 оронг бүрэн оруулна уу.');
    }
    final revision = _resetRevision;
    try {
      final response = await api.verifyResetCode(challenge.id, code);
      if (_disposed ||
          revision != _resetRevision ||
          !identical(challenge, _challenge)) {
        throw const AuthFailure(
          'Код шинэчлэгдсэн байна. Шинэ кодоо оруулна уу.',
        );
      }
      _resetToken = response.token;
      _resetExpiresAt = _now().add(Duration(seconds: response.expiresIn));
      return true;
    } catch (error) {
      final failure = AuthFailure.from(error);
      // A wrong code is an answer, not a fault: the page clears the field.
      if (failure.code == 'RESET_CODE_INVALID') return false;
      throw failure;
    }
  }

  Future<void> updatePassword(
    String email,
    String password, {
    String? confirmPassword,
  }) async {
    final confirmation = confirmPassword ?? password;
    if (!canResetPassword(email)) {
      throw const AuthFailure(
        'Баталгаажуулалтын хугацаа дууссан. Шинэ код авна уу.',
      );
    }
    if (!PasswordPolicy.isValid(password) || password != confirmation) {
      throw const AuthFailure(
        'Нууц үгийн шаардлага болон давталтаа шалгана уу.',
      );
    }
    final revision = _resetRevision;
    final authRevision = _revision;
    try {
      await api.resetPassword(
        resetToken: _resetToken!,
        password: password,
        confirmPassword: confirmation,
      );
      if (revision == _resetRevision) _forgetRecovery();
      // The password changed and the server ended every session. The pair is
      // already gone from memory when `_clear` reaches storage, and a pair left
      // there dies at the next launch, so a failed delete must not turn a done
      // reset into an error.
      if (authRevision == _revision) await _clear().catchError((Object _) {});
    } catch (error) {
      throw AuthFailure.from(error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    _forgetRecovery();
    api.dio.close(force: true);
    client.close(force: true);
    super.dispose();
  }
}
