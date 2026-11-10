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
    defaultValue: 'https://api-dev.dollsmanga.mn/api',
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
            !uri.hasQuery &&
            !uri.hasFragment &&
            (uri.scheme == 'https' || (isLocal && uri.scheme == 'http'))
        ? uri
        : null;
  }

  static bool get isLocal => environment == 'local';

  static bool get isStaging => environment == 'staging';

  static bool get isProduction => environment == 'production';

  static void validate() {
    if (!isLocal && !isStaging && !isProduction) {
      throw StateError('Unsupported APP_ENV: $environment');
    }

    if (webBaseUrl.isNotEmpty && webOrigin == null) {
      throw StateError('WEB_BASE_URL must be a valid HTTPS URL.');
    }

    if (isLocal) {
      return;
    }

    if (apiBaseUrl.isEmpty) {
      throw StateError('API_BASE_URL is required for $environment.');
    }

    final uri = Uri.tryParse(apiBaseUrl);

    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('API_BASE_URL must be a valid HTTPS URL.');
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
