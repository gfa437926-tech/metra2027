import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal encrypted key/value boundary so session handling can be tested
/// without a platform channel or a live identity provider.
abstract interface class MetraSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterMetraSecretStore implements MetraSecretStore {
  FlutterMetraSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MetraAuthTokens {
  const MetraAuthTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

/// Stores only opaque server-issued tokens. It does not decode or trust JWT
/// claims; authorization remains the API's responsibility.
class MetraSecureSessionStore {
  MetraSecureSessionStore({required MetraSecretStore secrets})
      : _secrets = secrets;

  static const _accessTokenKey = 'metra_local_access_token_v1';
  static const _refreshTokenKey = 'metra_local_refresh_token_v1';

  final MetraSecretStore _secrets;

  Future<void> save(MetraAuthTokens tokens) async {
    _validateToken(tokens.accessToken, 'invalid_access_token');
    _validateToken(tokens.refreshToken, 'invalid_refresh_token');

    try {
      await _secrets.write(_refreshTokenKey, tokens.refreshToken);
      await _secrets.write(_accessTokenKey, tokens.accessToken);
    } catch (_) {
      await clear();
      rethrow;
    }
  }

  Future<MetraAuthTokens?> read() async {
    final access = await _secrets.read(_accessTokenKey);
    final refresh = await _secrets.read(_refreshTokenKey);
    if (access == null && refresh == null) return null;
    if (access == null || refresh == null) {
      await clear();
      return null;
    }
    try {
      _validateToken(access, 'invalid_access_token');
      _validateToken(refresh, 'invalid_refresh_token');
    } on FormatException {
      await clear();
      return null;
    }
    return MetraAuthTokens(accessToken: access, refreshToken: refresh);
  }

  Future<String?> readAccessToken() async => (await read())?.accessToken;

  Future<void> clear() async {
    await _secrets.delete(_accessTokenKey);
    await _secrets.delete(_refreshTokenKey);
  }

  static void _validateToken(String value, String code) {
    if (value.isEmpty ||
        value != value.trim() ||
        value.length > 8192 ||
        value.contains(RegExp(r'[\\r\\n]'))) {
      throw FormatException(code);
    }
  }
}
