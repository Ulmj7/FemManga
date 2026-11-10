import 'package:flutter/foundation.dart';

enum MobilePlatform {
  android,
  ios;

  String get apiValue => name.toUpperCase();

  static MobilePlatform? get current {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => null,
    };
  }
}

Map<String, dynamic> authJsonObject(Object? value) {
  if (value is! Map) throw const FormatException('Expected an auth object');
  try {
    return Map<String, dynamic>.from(value);
  } catch (_) {
    throw const FormatException('Invalid auth object keys');
  }
}

String authJsonString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Missing auth response field');
  }
  return value;
}

DateTime authJsonDate(Map<String, dynamic> json, String key) {
  final value = DateTime.tryParse(authJsonString(json, key));
  if (value == null) throw const FormatException('Invalid auth expiry');
  return value.toUtc();
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.createdAt,
  });

  factory AuthUser.fromJson(Object? value) {
    final json = authJsonObject(value);
    return AuthUser(
      id: authJsonString(json, 'id'),
      email: authJsonString(json, 'email'),
      name: authJsonString(json, 'name'),
      role: authJsonString(json, 'role'),
      createdAt: authJsonDate(json, 'createdAt'),
    );
  }

  final String id, email, name, role;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'role': role,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

class AuthCredentials {
  const AuthCredentials({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAt,
    required this.refreshExpiresAt,
  });

  factory AuthCredentials.fromResponse(Object? value, DateTime now) {
    final json = authJsonObject(value);
    final seconds = json['accessExpiresIn'];
    if (seconds is! int || seconds <= 0) {
      throw const FormatException('Invalid access lifetime');
    }
    return AuthCredentials(
      user: AuthUser.fromJson(json['user']),
      accessToken: authJsonString(json, 'accessToken'),
      refreshToken: authJsonString(json, 'refreshToken'),
      accessExpiresAt: now.toUtc().add(Duration(seconds: seconds)),
      refreshExpiresAt: authJsonDate(json, 'refreshExpiresAt'),
    );
  }

  factory AuthCredentials.fromStorage(Object? value) {
    final json = authJsonObject(value);
    if (json['version'] != 1) {
      throw const FormatException('Unsupported auth storage version');
    }
    return AuthCredentials(
      user: AuthUser.fromJson(json['user']),
      accessToken: authJsonString(json, 'accessToken'),
      refreshToken: authJsonString(json, 'refreshToken'),
      accessExpiresAt: authJsonDate(json, 'accessExpiresAt'),
      refreshExpiresAt: authJsonDate(json, 'refreshExpiresAt'),
    );
  }

  final AuthUser user;
  final String accessToken, refreshToken;
  final DateTime accessExpiresAt, refreshExpiresAt;

  AuthCredentials withUser(AuthUser user) => AuthCredentials(
    user: user,
    accessToken: accessToken,
    refreshToken: refreshToken,
    accessExpiresAt: accessExpiresAt,
    refreshExpiresAt: refreshExpiresAt,
  );

  Map<String, dynamic> toStorage() => {
    'version': 1,
    'user': user.toJson(),
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'accessExpiresAt': accessExpiresAt.toUtc().toIso8601String(),
    'refreshExpiresAt': refreshExpiresAt.toUtc().toIso8601String(),
  };

  @override
  String toString() {
    final userId = user.id;
    return 'AuthCredentials(user: $userId)';
  }
}
