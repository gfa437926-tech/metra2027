/// API configuration for the standalone Flutter client.
///
/// Supply the deployed HTTPS API origin at build/run time:
/// flutter run --dart-define=METRA_API_BASE_URL=https://api.your-domain.example
///
/// The value is intentionally empty by default. Never ship an emulator-only or
/// plaintext HTTP endpoint in a production build.
class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment('METRA_API_BASE_URL');

  static bool get isConfigured => isValidUrl(baseUrl);

  static bool isValidUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.isAbsolute &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  /// Supabase project URLs must be HTTPS origins, not arbitrary URLs.
  /// Reject whitespace rather than accepting a value that would later be
  /// passed unchanged to Supabase.initialize and fail at runtime.
  static bool isValidSupabaseUrl(String value) {
    if (value.isEmpty || value != value.trim()) return false;
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.isAbsolute &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }
}
