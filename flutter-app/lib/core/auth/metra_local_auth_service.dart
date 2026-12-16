import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../api_config.dart';
import '../api/metra_api_client.dart';
import 'metra_secure_session_store.dart';

class MetraAuthException implements Exception {
  const MetraAuthException(this.statusCode, this.code);

  final int statusCode;
  final String code;

  @override
  String toString() => 'MetraAuthException($statusCode, $code)';
}

class MetraAuthSession {
  const MetraAuthSession({required this.userId, this.email});

  final String userId;
  final String? email;
}

/// METRA-owned password authentication. JWT contents are inspected only to
/// schedule refresh; every authorization decision remains server-side.
class MetraLocalAuthService {
  MetraLocalAuthService({
    required MetraSecureSessionStore sessionStore,
    String baseUrl = ApiConfig.baseUrl,
    http.Client? client,
  })  : _sessionStore = sessionStore,
        _baseUri = Uri.tryParse(baseUrl.trim()),
        _client = client ?? http.Client();

  final MetraSecureSessionStore _sessionStore;
  final Uri? _baseUri;
  final http.Client _client;
  Future<String?>? _refreshInFlight;
  String? _email;

  bool get isConfigured => ApiConfig.isValidUrl(_baseUri?.toString() ?? '');

  MetraApiClient createApiClient({http.Client? client}) => MetraApiClient(
        baseUrl: _baseUri?.toString() ?? '',
        accessTokenProvider: accessToken,
        onUnauthorized: refreshAccessToken,
        client: client,
      );

  Future<MetraAuthSession> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) {
      throw const MetraAuthException(503, 'api_not_configured');
    }
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.length < 3 ||
        normalizedEmail.length > 254 ||
        !normalizedEmail.contains('@') ||
        password.length < 8 ||
        password.length > 128) {
      throw const MetraAuthException(400, 'invalid_credentials_format');
    }

    final response = await _post('/api/v1/auth/login', {
      'email': normalizedEmail,
      'password': password,
    });
    if (response.statusCode != 200) {
      throw MetraAuthException(response.statusCode, _safeErrorCode(response));
    }

    final tokens = _parseTokens(response);
    await _sessionStore.save(tokens);
    _email = normalizedEmail;
    final userId = _readUserId(response);
    if (userId == null) {
      await _sessionStore.clear();
      throw const MetraAuthException(502, 'invalid_auth_response');
    }
    return MetraAuthSession(userId: userId, email: _email);
  }

  Future<MetraAuthSession?> restoreSession() async {
    final tokens = await _sessionStore.read();
    if (tokens == null) return null;
    try {
      final token = await accessToken();
      if (token == null) return null;
      final userId = _subjectFromJwt(token);
      if (userId == null || userId.isEmpty) {
        // Never invent an identity when restoring a persisted credential.
        // The API remains authoritative; without a stable subject, fail closed.
        await _sessionStore.clear();
        _email = null;
        return null;
      }
      return MetraAuthSession(userId: userId, email: _email);
    } on MetraAuthException {
      await _sessionStore.clear();
      return null;
    } catch (_) {
      await _sessionStore.clear();
      return null;
    }
  }

  Future<String?> accessToken() async {
    final tokens = await _sessionStore.read();
    if (tokens == null) return null;
    if (_expiresSoon(tokens.accessToken)) {
      return refreshAccessToken();
    }
    return tokens.accessToken;
  }

  Future<String?> refreshAccessToken() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;
    final operation = _refresh();
    _refreshInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_refreshInFlight, operation)) _refreshInFlight = null;
    });
  }

  Future<String?> _refresh() async {
    final tokens = await _sessionStore.read();
    if (tokens == null) return null;
    final response = await _post('/api/v1/auth/refresh', {
      'refreshToken': tokens.refreshToken,
    });
    if (response.statusCode != 200) {
      await _sessionStore.clear();
      throw MetraAuthException(response.statusCode, _safeErrorCode(response));
    }
    final rotated = _parseTokens(response);
    await _sessionStore.save(rotated);
    return rotated.accessToken;
  }

  Future<void> signOut() async {
    final tokens = await _sessionStore.read();
    if (tokens == null) return;
    try {
      final access = await accessToken();
      final current = await _sessionStore.read();
      if (access != null && current != null && isConfigured) {
        await _client.post(
          _baseUri!.resolve('/api/v1/auth/logout'),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $access',
          },
          body: jsonEncode({'refreshToken': current.refreshToken}),
        );
      }
    } catch (_) {
      // Local sign-out must still clear credentials when the API is offline.
    } finally {
      await _sessionStore.clear();
      _email = null;
    }
  }

  Future<http.Response> _post(String path, Map<String, Object?> body) async {
    if (!isConfigured) {
      throw const MetraAuthException(503, 'api_not_configured');
    }
    try {
      return await _client.post(
        _baseUri!.resolve(path),
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );
    } on Exception {
      throw const MetraAuthException(503, 'authentication_service_unavailable');
    }
  }

  static MetraAuthTokens _parseTokens(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('invalid_auth_response');
      }
      final access = decoded['access_token'];
      final refresh = decoded['refresh_token'];
      if (access is! String || refresh is! String || access.isEmpty || refresh.isEmpty) {
        throw const FormatException('invalid_auth_response');
      }
      return MetraAuthTokens(accessToken: access, refreshToken: refresh);
    } on FormatException {
      throw const MetraAuthException(502, 'invalid_auth_response');
    }
  }

  static String? _readUserId(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final value = decoded is Map<String, dynamic> ? decoded['user_id'] : null;
      return value?.toString();
    } catch (_) {
      return null;
    }
  }

  static String _safeErrorCode(http.Response response) {
    if (response.statusCode == 401) return 'invalid_credentials';
    if (response.statusCode == 429) return 'too_many_attempts';
    if (response.statusCode >= 500) return 'authentication_service_unavailable';
    return 'authentication_request_rejected';
  }

  static bool _expiresSoon(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return true;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final expiry = payload is Map<String, dynamic> ? payload['exp'] : null;
      if (expiry is! num) return true;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        (expiry * 1000).round(),
        isUtc: true,
      );
      return !expiresAt.isAfter(DateTime.now().toUtc().add(const Duration(seconds: 60)));
    } catch (_) {
      return true;
    }
  }

  static String? _subjectFromJwt(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final subject = payload is Map<String, dynamic> ? payload['sub'] : null;
      return subject is String && subject.isNotEmpty ? subject : null;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close();
}
