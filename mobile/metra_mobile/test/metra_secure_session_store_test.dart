import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_secure_session_store.dart';

class _MemorySecrets implements MetraSecretStore {
  final values = <String, String>{};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('secure_storage_write_failed');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  late _MemorySecrets secrets;
  late MetraSecureSessionStore sessions;

  setUp(() {
    secrets = _MemorySecrets();
    sessions = MetraSecureSessionStore(secrets: secrets);
  });

  test('persists and reads opaque access and refresh tokens', () async {
    const tokens = MetraAuthTokens(
      accessToken: 'server-access-token',
      refreshToken: 'server-refresh-token',
    );

    await sessions.save(tokens);
    final restored = await sessions.read();

    expect(restored?.accessToken, tokens.accessToken);
    expect(restored?.refreshToken, tokens.refreshToken);
    expect(await sessions.readAccessToken(), tokens.accessToken);
  });

  test('returns no session when storage is empty', () async {
    expect(await sessions.read(), isNull);
  });

  test('clears an incomplete session instead of accepting one token', () async {
    secrets.values['metra_local_access_token_v1'] = 'access-only';

    expect(await sessions.read(), isNull);
    expect(secrets.values, isEmpty);
  });

  test('rejects whitespace and oversized tokens before writing', () async {
    await expectLater(
      sessions.save(const MetraAuthTokens(
        accessToken: ' access ',
        refreshToken: 'refresh',
      )),
      throwsA(isA<FormatException>()),
    );
    expect(secrets.values, isEmpty);

    await expectLater(
      sessions.save(MetraAuthTokens(
        accessToken: List.filled(8193, 'a').join(),
        refreshToken: 'refresh',
      )),
      throwsA(isA<FormatException>()),
    );
    expect(secrets.values, isEmpty);
  });

  test('clears partial writes when secure storage fails', () async {
    secrets.failWrites = true;

    await expectLater(
      sessions.save(const MetraAuthTokens(
        accessToken: 'access',
        refreshToken: 'refresh',
      )),
      throwsA(isA<StateError>()),
    );
    expect(secrets.values, isEmpty);
  });

  test('logout clears both tokens', () async {
    await sessions.save(const MetraAuthTokens(
      accessToken: 'access',
      refreshToken: 'refresh',
    ));

    await sessions.clear();

    expect(await sessions.read(), isNull);
    expect(secrets.values, isEmpty);
  });
}
