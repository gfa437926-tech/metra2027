import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/auth/metra_local_auth_service.dart';
import 'package:metra_mobile/core/auth/metra_secure_session_store.dart';

class _MemorySecrets implements MetraSecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

String _jwt(
  DateTime expiry, {
  String? subject = '11111111-1111-4111-8111-111111111111',
}) {
  final claims = <String, Object>{
    'exp': expiry.millisecondsSinceEpoch ~/ 1000,
  };
  if (subject != null) claims['sub'] = subject;
  final payload = base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '');
  return 'header.$payload.signature';
}

http.Response _tokens({
  required String access,
  required String refresh,
}) =>
    http.Response(jsonEncode({
      'access_token': access,
      'refresh_token': refresh,
      'token_type': 'Bearer',
      'expires_in': 600,
      'user_id': '11111111-1111-4111-8111-111111111111',
    }), 200, headers: {'content-type': 'application/json'});

void main() {
  late _MemorySecrets secrets;
  late MetraSecureSessionStore store;

  setUp(() {
    secrets = _MemorySecrets();
    store = MetraSecureSessionStore(secrets: secrets);
  });

  test('sign-in stores server-issued tokens and returns the canonical user id', () async {
    final access = _jwt(DateTime.now().toUtc().add(const Duration(minutes: 10)));
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/v1/auth/login');
        expect(jsonDecode(request.body), {
          'email': 'operator@example.test',
          'password': 'Metra-Password-2026!',
        });
        return _tokens(access: access, refresh: 'opaque-refresh-token');
      }),
    );

    final session = await service.signIn(
      email: 'Operator@Example.Test',
      password: 'Metra-Password-2026!',
    );

    expect(session.userId, '11111111-1111-4111-8111-111111111111');
    expect(session.email, 'operator@example.test');
    expect((await store.read())?.accessToken, access);
    expect((await store.read())?.refreshToken, 'opaque-refresh-token');
    service.close();
  });

  test('failed login never creates a local session', () async {
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((_) async => http.Response('unauthorized', 401)),
    );

    await expectLater(
      service.signIn(email: 'operator@example.test', password: 'wrong-password'),
      throwsA(isA<MetraAuthException>().having((e) => e.code, 'code', 'invalid_credentials')),
    );
    expect(await store.read(), isNull);
    service.close();
  });

  test('expired access token refreshes and atomically replaces both tokens', () async {
    final expired = _jwt(DateTime.now().toUtc().subtract(const Duration(minutes: 1)));
    final fresh = _jwt(DateTime.now().toUtc().add(const Duration(minutes: 20)));
    await store.save(const MetraAuthTokens(
      accessToken: 'placeholder',
      refreshToken: 'old-refresh-token',
    ));
    await secrets.write('metra_local_access_token_v1', expired);

    var calls = 0;
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((request) async {
        calls++;
        expect(request.url.path, '/api/v1/auth/refresh');
        expect(jsonDecode(request.body), {'refreshToken': 'old-refresh-token'});
        return _tokens(access: fresh, refresh: 'new-refresh-token');
      }),
    );

    expect(await service.accessToken(), fresh);
    expect(calls, 1);
    final saved = await store.read();
    expect(saved?.accessToken, fresh);
    expect(saved?.refreshToken, 'new-refresh-token');
    service.close();
  });

  test('concurrent refresh requests share one rotation request', () async {
    final expired = _jwt(DateTime.now().toUtc().subtract(const Duration(minutes: 1)));
    final fresh = _jwt(DateTime.now().toUtc().add(const Duration(minutes: 10)));
    await store.save(MetraAuthTokens(
      accessToken: expired,
      refreshToken: 'one-time-refresh-token',
    ));

    final response = Completer<http.Response>();
    var calls = 0;
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((_) {
        calls++;
        return response.future;
      }),
    );

    final first = service.refreshAccessToken();
    final second = service.refreshAccessToken();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    response.complete(_tokens(access: fresh, refresh: 'rotated-refresh-token'));
    expect(await Future.wait([first, second]), [fresh, fresh]);
    expect(calls, 1);
    service.close();
  });

  test('API client refreshes once after an unauthorized response and retries', () async {
    final current = _jwt(DateTime.now().toUtc().add(const Duration(minutes: 10)));
    final fresh = _jwt(DateTime.now().toUtc().add(const Duration(minutes: 20)));
    await store.save(MetraAuthTokens(
      accessToken: current,
      refreshToken: 'refresh-before-401',
    ));
    final auth = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/refresh');
        return _tokens(access: fresh, refresh: 'refresh-after-401');
      }),
    );

    var apiCalls = 0;
    final api = auth.createApiClient(client: MockClient((request) async {
      apiCalls++;
      if (apiCalls == 1) {
        expect(request.headers['authorization'], 'Bearer $current');
        return http.Response('unauthorized', 401);
      }
      expect(request.headers['authorization'], 'Bearer $fresh');
      return http.Response('[]', 200);
    }));

    expect(await api.getAuthorities(), isEmpty);
    expect(apiCalls, 2);
    expect((await store.read())?.refreshToken, 'refresh-after-401');
    api.close();
    auth.close();
  });


  test('restore session fails closed when access token has no subject', () async {
    final tokenWithoutSubject = _jwt(
      DateTime.now().toUtc().add(const Duration(minutes: 10)),
      subject: null,
    );
    await store.save(MetraAuthTokens(
      accessToken: tokenWithoutSubject,
      refreshToken: 'refresh-without-subject',
    ));
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((_) async => http.Response('unexpected request', 500)),
    );

    expect(await service.restoreSession(), isNull);
    expect(await store.read(), isNull);
    service.close();
  });

  test('sign-out clears the local session even when the API is unavailable', () async {
    await store.save(const MetraAuthTokens(
      accessToken: 'valid-access-token',
      refreshToken: 'valid-refresh-token',
    ));
    final service = MetraLocalAuthService(
      baseUrl: 'https://api.example.test',
      sessionStore: store,
      client: MockClient((_) async => http.Response('offline', 503)),
    );

    await service.signOut();

    expect(await store.read(), isNull);
    service.close();
  });
}
