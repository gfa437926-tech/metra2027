import 'package:flutter/foundation.dart';

/// API configuration for the standalone Flutter client.
///
/// Production providers require HTTPS. Plain HTTP is accepted only for
/// loopback hosts and the Android emulator's host-loopback alias when an
/// explicit non-release local build is used.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment('METRA_API_BASE_URL');
  static const String backendMode =
      String.fromEnvironment('METRA_BACKEND_MODE', defaultValue: 'local');

  /// Local HTTP is allowed only for native clients. Release builds may use it
  /// solely on Windows desktop, where the trial API is installed as a
  /// loopback-only Windows service. Android/iOS/Web release builds stay HTTPS-only.
  static bool get isLocalMode => supportsLocalMode(
        mode: backendMode,
        releaseBuild: kReleaseMode,
        isWeb: kIsWeb,
        platform: defaultTargetPlatform,
      );

  /// Centralizes the local-mode boundary so release-target policy is testable.
  static bool supportsLocalMode({
    required String mode,
    required bool releaseBuild,
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (mode != 'local' || isWeb) return false;
    if (!releaseBuild) return true;
    return platform == TargetPlatform.windows;
  }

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

    // 10.0.2.2 is the Android emulator's fixed host-loopback alias. It is
    // accepted only in explicit non-release local mode; arbitrary LAN and
    // public HTTP endpoints remain rejected.
    final host = uri.host.toLowerCase();
    return const {'localhost', '127.0.0.1', '::1', '10.0.2.2'}
        .contains(host);
  }
}
