import 'package:flutter/foundation.dart';

/// API configuration for the standalone Flutter client.
///
/// Production providers require HTTPS. Plain HTTP is accepted only for
/// loopback hosts when an explicit non-release local build is used.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment('METRA_API_BASE_URL');
  static const String backendMode =
      String.fromEnvironment('METRA_BACKEND_MODE', defaultValue: 'supabase');

  /// Local mode is deliberately unavailable in release builds.
  static bool get isLocalMode => backendMode == 'local' && !kReleaseMode;

  static bool get isConfigured =>
      isValidUrl(baseUrl, allowLocalHttp: isLocalMode);

  static bool isValidUrl(String value, {bool allowLocalHttp = false}) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.isAbsolute ||
        uri.host.isEmpty ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }

    if (uri.scheme == 'https') return true;
    if (!allowLocalHttp || uri.scheme != 'http') return false;

    // Keep the client origin aligned with the API's loopback-only local
    // authentication and health endpoints. Android emulators should use an
    // ADB reverse tunnel rather than a host-gateway address that is not
    // loopback from the API process's perspective.
    final host = uri.host.toLowerCase();
    return const {'localhost', '127.0.0.1', '::1'}.contains(host);
  }
}
