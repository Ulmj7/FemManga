import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/auth_failure.dart';
import '../domain/mobile_auth.dart';

abstract interface class AuthKeyValueStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureAuthKeyValueStorage implements AuthKeyValueStorage {
  const SecureAuthKeyValueStorage([
    this.storage = const FlutterSecureStorage(),
  ]);
  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

/// One secure value holds the rotated pair. Logout preserves the installation
/// UUID and the app's separate reading/preferences storage.
class MobileAuthStore {
  MobileAuthStore(this.storage, {String? namespace})
    : _sessionKey = namespace == null ? sessionKey : '$sessionKey.$namespace',
      _deviceKey = namespace == null ? deviceKey : '$deviceKey.$namespace';

  static const sessionKey = 'dolls.mobile.auth.v1';
  static const deviceKey = 'dolls.mobile.device.v1';
  final String _sessionKey, _deviceKey;
  final AuthKeyValueStorage storage;
  Future<void> _writes = Future<void>.value();
  Future<String>? _device;

  Future<AuthCredentials?> readSession() async {
    await _writes;
    final raw = await storage.read(_sessionKey);
    return raw == null ? null : AuthCredentials.fromStorage(jsonDecode(raw));
  }

  Future<void> saveSession(AuthCredentials? session) {
    final operation = _writes.then((_) async {
      try {
        if (session == null) {
          await storage.delete(_sessionKey);
        } else {
          await storage.write(_sessionKey, jsonEncode(session.toStorage()));
        }
      } catch (_) {
        throw AuthFailure.storage;
      }
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<String> deviceId() =>
      _device ??= _loadDeviceId().catchError((Object error, StackTrace stack) {
        _device = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<String> _loadDeviceId() async {
    try {
      final existing = await storage.read(_deviceKey);
      if (existing != null &&
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            caseSensitive: false,
          ).hasMatch(existing)) {
        return existing;
      }
      final random = Random.secure();
      final bytes = List.generate(16, (_) => random.nextInt(256));
      bytes[6] = (bytes[6] & 0x0f) | 0x40;
      bytes[8] = (bytes[8] & 0x3f) | 0x80;
      final hex = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      final id = [
        hex.substring(0, 8),
        hex.substring(8, 12),
        hex.substring(12, 16),
        hex.substring(16, 20),
        hex.substring(20),
      ].join('-');
      await storage.write(_deviceKey, id);
      return id;
    } catch (_) {
      throw AuthFailure.storage;
    }
  }
}
