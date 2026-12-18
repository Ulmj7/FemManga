import 'package:flutter/foundation.dart';

import '../features/home/home_routes.dart';

/// Build-time switches (`--dart-define=NAME=value`).
abstract final class AppConfig {
  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'local',
  );

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: usesNovelleBackend ? '' : 'https://api-dev.dollsmanga.mn/api',
  );

  static const String webBaseUrl = String.fromEnvironment('WEB_BASE_URL');

  /// [webBaseUrl] as a validated origin, or `null` when it is unset.
  static Uri? get webOrigin => _origin(webBaseUrl);

  static Uri? _origin(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
            uri.hasAuthority &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty &&
            !uri.hasQuery &&
            !uri.hasFragment &&
            (uri.scheme == 'https' ||
                (uri.scheme == 'http' && (isLocal || isLanDemo)))
        ? uri
        : null;
  }

  static bool get isLocal => environment == 'local';

  static const bool isLanDemo = environment == 'lan';

  static const bool isHosted = environment == 'hosted';

  static const bool usesNovelleBackend = isLanDemo || isHosted;

  static bool get isStaging => environment == 'staging';

  static bool get isProduction => environment == 'production';

  static void validate() {
    if (!isLocal && !isStaging && !isProduction && !usesNovelleBackend) {
      throw StateError('Unsupported APP_ENV: $environment');
    }

    if (isLanDemo &&
        (!kDebugMode ||
            kIsWeb ||
            defaultTargetPlatform != TargetPlatform.android)) {
      throw StateError('APP_ENV=lan requires an Android debug build.');
    }

    if (webBaseUrl.isNotEmpty && webOrigin == null) {
      throw StateError(
        'WEB_BASE_URL must be a valid web URL for $environment.',
      );
    }

    final uri = _origin(apiBaseUrl);
    if (isHosted && (uri == null || uri.scheme != 'https')) {
      throw StateError('Set API_BASE_URL to the hosted HTTPS API URL.');
    }
    if (uri == null) {
      throw StateError(
        isLanDemo
            ? 'Set API_BASE_URL to the local server URL, including its API prefix.'
            : 'API_BASE_URL must be a valid URL for $environment.',
      );
    }

    if (isLanDemo &&
        (uri.host == 'localhost' ||
            uri.host.endsWith('.localhost') ||
            uri.host.startsWith('127.') ||
            uri.host == '::1' ||
            uri.host == '0.0.0.0' ||
            uri.host == '10.0.3.2')) {
      throw StateError(
        'Use the computer’s network IP or Android Emulator’s 10.0.2.2 in API_BASE_URL.',
      );
    }

    if (isProduction && uri.host.contains('api-dev.')) {
      throw StateError('Production cannot use the staging API.');
    }
  }

  /// Debug builds may start elsewhere,
  /// e.g. `DOLLS_INITIAL_ROUTE=/debug/states`.
  static String get initialLocation => kDebugMode
      ? const String.fromEnvironment(
          'DOLLS_INITIAL_ROUTE',
          defaultValue: HomeRoutes.home,
        )
      : HomeRoutes.home;
}
