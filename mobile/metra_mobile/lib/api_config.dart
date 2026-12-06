import 'dart:convert';

/// API configuration for the standalone Flutter client.
///
/// Supply the API origin at build/run time:
/// ```
/// flutter run --dart-define=METRA_API_BASE_URL=https://api.your-domain.example
/// # local only:
/// flutter run --dart-define=METRA_API_BASE_URL=http://127.0.0.1:5000
/// ```
///
/// Defaults are empty. Production and any non-loopback host must use HTTPS.
/// HTTP is permitted only for loopback so workstation `supabase start` / local
/// API can be used without cloud linking.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment('METRA_API_BASE_URL');

  static bool get isConfigured => isValidUrl(baseUrl);

  static bool isValidUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.isAbsolute ||
        uri.host.isEmpty ||
        !(uri.path.isEmpty || uri.path == '/') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    return _isAllowedScheme(uri);
  }

  /// Supabase project URLs must be secure origins, or loopback HTTP for CLI.
  /// Reject whitespace rather than accepting a value that would later be
  /// passed unchanged to Supabase.initialize and fail at runtime.
  static bool isValidSupabaseUrl(String value) {
    if (value.isEmpty || value != value.trim()) return false;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.isAbsolute ||
        uri.host.isEmpty ||
        !(uri.path.isEmpty || uri.path == '/') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    return _isAllowedScheme(uri);
  }

  /// Accepts Supabase publishable keys and legacy anon JWTs only.
  ///
  /// Secret keys (including legacy service_role JWTs) must never be embedded
  /// in a mobile binary because build-time defines are recoverable by users.
  static bool isValidSupabasePublishableKey(String value) {
    if (value.isEmpty || value != value.trim()) return false;
    if (value.startsWith('sb_publishable_')) {
      return value.length > 'sb_publishable_'.length;
    }
    if (value.startsWith('sb_secret_')) return false;

    final parts = value.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map<String, dynamic> && payload['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }

  static bool _isAllowedScheme(Uri uri) {
    if (uri.scheme == 'https') return true;
    // Local API / Supabase CLI only — never accept LAN or public HTTP.
    return uri.scheme == 'http' && _isLoopbackHost(uri.host);
  }

  static bool _isLoopbackHost(String host) {
    final h = host.toLowerCase();
    return h == 'localhost' || h == '127.0.0.1' || h == '::1';
  }
}
