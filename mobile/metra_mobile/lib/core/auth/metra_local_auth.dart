import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../api_config.dart';

class MetraLocalAuthException implements Exception {
  const MetraLocalAuthException(this.statusCode, this.code);

  final int statusCode;
  final String code;
}

/// Local bootstrap session for a loopback-only METRA API.
/// The bearer token is stored only in platform secure storage; no password is
/// persisted and no token is written to browser storage.
class MetraLocalAuthSession {
  MetraLocalAuthSession({
    FlutterSecureStorage? storage,
    http.Client? client,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _client = client ?? http.Client();

  static const _sessionKey = 'metra2027_local_api_access_token';
  static const _requestTimeout = Duration(seconds: 12);
  final FlutterSecureStorage _storage;
  final http.Client _client;
  String? _token;

  bool get isSignedIn => _token != null;
  String? get userId => _claims(_token)?['sub'] as String?;

  Future<String?> accessToken() async => _token;

  Future<void> restore() async {
    if (kIsWeb || !ApiConfig.isLocalMode) return;
    final stored = await _storage.read(key: _sessionKey);
    if (stored == null || !_isUsableToken(stored)) {
      if (stored != null) await _storage.delete(key: _sessionKey);
      _token = null;
      return;
    }
    _token = stored;
  }

  Future<void> signIn(String password) async {
    if (kIsWeb || !ApiConfig.isLocalMode || !ApiConfig.isConfigured) {
      throw const MetraLocalAuthException(503, 'local_auth_unavailable');
    }
    if (password.length < 16 || password.length > 256) {
      throw const MetraLocalAuthException(400, 'invalid_local_password');
    }

    final uri = Uri.parse(ApiConfig.baseUrl.trim()).resolve(
      '/api/v1/auth/local/token',
    );
    late final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {'Accept': 'application/json', 'Content-Type': 'application/json'},
            body: jsonEncode({'password': password}),
          )
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const MetraLocalAuthException(408, 'local_auth_timeout');
    } on http.ClientException {
      throw const MetraLocalAuthException(503, 'local_auth_network_error');
    }

    if (response.statusCode != 200) {
      final code = switch (response.statusCode) {
        401 => 'invalid_local_credentials',
        404 => 'local_auth_not_available',
        429 => 'too_many_local_auth_attempts',
        503 => 'local_auth_not_configured',
        _ => 'local_auth_failed',
      };
      throw MetraLocalAuthException(response.statusCode, code);
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded['accessToken'] is! String) {
      throw const MetraLocalAuthException(502, 'invalid_local_token_response');
    }
    final token = decoded['accessToken'] as String;
    if (!_isUsableToken(token)) {
      throw const MetraLocalAuthException(502, 'invalid_local_token');
    }

    // Persist first. A secure-storage failure must not create a signed-in UI
    // state that cannot be restored after process restart.
    await _storage.write(key: _sessionKey, value: token);
    _token = token;
  }

  Future<void> signOut() async {
    _token = null;
    await _storage.delete(key: _sessionKey);
  }

  bool _isUsableToken(String token) {
    final claims = _claims(token);
    final subject = claims?['sub'];
    final expiry = claims?['exp'];
    if (subject is! String ||
        subject.isEmpty ||
        subject != subject.trim() ||
        expiry is! num) {
      return false;
    }
    final expiresAt = DateTime.fromMillisecondsSinceEpoch(
      expiry.toInt() * 1000,
      isUtc: true,
    );
    return expiresAt.isAfter(DateTime.now().toUtc().add(const Duration(seconds: 30)));
  }

  Map<String, dynamic>? _claims(String? token) {
    if (token == null) return null;
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final decoded = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
        return null;
      }
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}
