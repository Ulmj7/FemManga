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
    defaultValue: environment == 'lan'
        ? ''
        : 'https://api-dev.dollsmanga.mn/api',
  );

  static const bool useMockAccountData = bool.fromEnvironment(
    'DOLLS_MOCK_ACCOUNT_DATA',
    defaultValue: true,
  );

  static const bool useMockCatalog = bool.fromEnvironment(
    'DOLLS_MOCK_CATALOG',
    defaultValue: false,
  );

  /// `true` selects the bundled chat samples instead of the chat API. The
  /// rooms, history and posting need a Premium or staff account.
  static const bool useMockData = bool.fromEnvironment(
    'DOLLS_MOCK_DATA',
    defaultValue: false,
  );

  /// Origin of the Doll's Manga web frontend. The API serves a few images (chat
  /// room thumbnails such as `/images/...`) relative to it, not to the API.
  /// Empty when unset: those images are then left out instead of guessed at.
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

  static bool get isStaging => environment == 'staging';

  static bool get isProduction => environment == 'production';

  static void validate() {
    if (!isLocal && !isStaging && !isProduction && !isLanDemo) {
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
    if (uri == null) {
      throw StateError(
        isLanDemo
            ? 'Set API_BASE_URL to the computer’s LAN API URL, including its API prefix.'
            : 'API_BASE_URL must be a valid URL for $environment.',
      );
    }

    if (isLanDemo &&
        (uri.host == 'localhost' ||
            uri.host.endsWith('.localhost') ||
            uri.host.startsWith('127.') ||
            uri.host == '::1' ||
            uri.host == '0.0.0.0' ||
            uri.host == '10.0.2.2' ||
            uri.host == '10.0.3.2')) {
      throw StateError(
        'Use the computer’s Wi-Fi or Ethernet IP in API_BASE_URL.',
      );
    }

    if (isLanDemo && useMockCatalog) {
      throw StateError('APP_ENV=lan requires DOLLS_MOCK_CATALOG=false.');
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
