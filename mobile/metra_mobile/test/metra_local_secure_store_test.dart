import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemorySecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  bool failWrites = false;
  bool failReads = false;
  bool returnCorruptReadback = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('simulated secure backend read failure');
    final value = values[key];
    if (value == null) return null;
    return returnCorruptReadback ? '$value-corrupt' : value;
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('simulated secure backend failure');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('legacy plaintext is removed only after protected readback verifies', () async {
    final backend = MemorySecureBackend();
    final vault = MetraLocalSecureStore.forTesting(
      backend: backend,
      allowLegacyPreferencesMigration: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"temperature":18}');

    final value = await vault.read(
      key: 'secure.payload',
      legacyPreferencesKey: 'legacy.payload',
    );

    expect(value, '{"temperature":18}');
    expect(backend.values['secure.payload'], '{"temperature":18}');
    expect(prefs.getString('legacy.payload'), isNull);
  });

  test('failed protected write preserves legacy value and throws', () async {
    final backend = MemorySecureBackend()..failWrites = true;
    final vault = MetraLocalSecureStore.forTesting(
      backend: backend,
      allowLegacyPreferencesMigration: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"sensitive":"value"}');

    await expectLater(
      vault.read(
        key: 'secure.payload',
        legacyPreferencesKey: 'legacy.payload',
      ),
      throwsA(isA<StateError>()),
    );
    expect(prefs.getString('legacy.payload'), '{"sensitive":"value"}');
  });

  test('unverified protected migration never returns legacy plaintext', () async {
    final backend = MemorySecureBackend()..returnCorruptReadback = true;
    final vault = MetraLocalSecureStore.forTesting(
      backend: backend,
      allowLegacyPreferencesMigration: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"sensitive":"value"}');

    await expectLater(
      vault.read(
        key: 'secure.payload',
        legacyPreferencesKey: 'legacy.payload',
      ),
      throwsA(isA<StateError>()),
    );
    expect(prefs.getString('legacy.payload'), '{"sensitive":"value"}');
  });

  test('protected read failure never falls back to legacy plaintext', () async {
    final backend = MemorySecureBackend()..failReads = true;
    final vault = MetraLocalSecureStore.forTesting(
      backend: backend,
      allowLegacyPreferencesMigration: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"sensitive":"must-remain-protected"}');

    await expectLater(
      vault.read(
        key: 'secure.payload',
        legacyPreferencesKey: 'legacy.payload',
      ),
      throwsA(isA<StateError>()),
    );

    expect(prefs.getString('legacy.payload'), '{"sensitive":"must-remain-protected"}');
    expect(backend.values, isEmpty);
  });

  test('explicit test backend does not import unrelated legacy preferences', () async {
    final backend = MemorySecureBackend();
    final vault = MetraLocalSecureStore.forTesting(backend: backend);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"unrelated":"value"}');

    final value = await vault.read(
      key: 'secure.payload',
      legacyPreferencesKey: 'legacy.payload',
    );

    expect(value, isNull);
    expect(backend.values, isEmpty);
    expect(prefs.getString('legacy.payload'), '{"unrelated":"value"}');
  });

  test('protected values are read before any legacy plaintext fallback', () async {
    final backend = MemorySecureBackend();
    final vault = MetraLocalSecureStore.forTesting(
      backend: backend,
      allowLegacyPreferencesMigration: true,
    );
    backend.values['secure.payload'] = '{"encrypted":"opaque-to-caller"}';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('legacy.payload', '{"plaintext":"must-not-win"}');

    final value = await vault.read(
      key: 'secure.payload',
      legacyPreferencesKey: 'legacy.payload',
    );

    expect(value, '{"encrypted":"opaque-to-caller"}');
    expect(prefs.getString('legacy.payload'), '{"plaintext":"must-not-win"}');
  });
}
