import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal key/value boundary for protected on-device application payloads.
///
/// Production uses the existing flutter_secure_storage dependency. Its
/// platform implementations use Android RSA-OAEP + AES-GCM, Apple Keychain,
/// and WebCrypto on HTTPS (the package documents WebCrypto as experimental).
abstract interface class MetraLocalSecureBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _PlatformSecureBackend implements MetraLocalSecureBackend {
  _PlatformSecureBackend()
      : _storage = const FlutterSecureStorage(
          aOptions: AndroidOptions(
            migrateWithBackup: true,
            resetOnError: false,
          ),
          iOptions: IOSOptions(
            accessibility: KeychainAccessibility.unlocked_this_device,
            synchronizable: false,
          ),
        );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) {
    if (kIsWeb) {
      throw UnsupportedError(
        'Sensitive browser persistence is disabled until WebCrypto hosting controls are approved.',
      );
    }
    return _storage.read(
      key: key,
      iOptions: const IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
        synchronizable: false,
      ),
    );
  }

  @override
  Future<void> write(String key, String value) {
    if (kIsWeb) {
      throw UnsupportedError(
        'Sensitive browser persistence is disabled until WebCrypto hosting controls are approved.',
      );
    }
    return _storage.write(
      key: key,
      value: value,
      iOptions: const IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
        synchronizable: false,
      ),
    );
  }

  @override
  Future<void> delete(String key) {
    if (kIsWeb) {
      throw UnsupportedError(
        'Sensitive browser persistence is disabled until WebCrypto hosting controls are approved.',
      );
    }
    return _storage.delete(
      key: key,
      iOptions: const IOSOptions(
        accessibility: KeychainAccessibility.unlocked_this_device,
        synchronizable: false,
      ),
    );
  }
}

/// Test-only adapter that preserves the existing SharedPreferences test
/// fixtures. It is never selected by the production singleton.
class _SharedPreferencesTestBackend implements MetraLocalSecureBackend {
  // Every test adapter reads and writes the same SharedPreferences singleton,
  // so separate adapter instances must share one persistence queue.
  static final Object _sharedCoordinationKey = Object();

  Object get coordinationKey => _sharedCoordinationKey;

  @override
  Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String key, String value) async {
    final ok = await (await SharedPreferences.getInstance()).setString(key, value);
    if (!ok) throw StateError('Test secure-store write failed');
  }

  @override
  Future<void> delete(String key) async {
    await (await SharedPreferences.getInstance()).remove(key);
  }
}

/// Protected local payload store with a verified, one-time legacy migration.
///
/// The old plaintext value is removed only after the protected backend has
/// written and read back the exact value. If protection fails, the operation
/// throws and callers must not silently fall back to plaintext.
class MetraLocalSecureStore {
  MetraLocalSecureStore._(this._backend);

  static MetraLocalSecureStore _instance =
      MetraLocalSecureStore._(_PlatformSecureBackend());

  static MetraLocalSecureStore get instance => _instance;

  @visibleForTesting
  static void useSharedPreferencesForTesting() {
    _instance = MetraLocalSecureStore._(_SharedPreferencesTestBackend());
  }

  factory MetraLocalSecureStore.forTesting({
    MetraLocalSecureBackend? backend,
  }) =>
      MetraLocalSecureStore._(
        backend ?? _SharedPreferencesTestBackend(),
      );

  final MetraLocalSecureBackend _backend;

  /// Identity used to serialize transactions only when they share the same
  /// physical secure backend. Independent stores (including isolated tests)
  /// must never block one another's persistence queues.
  Object get coordinationKey => _backend is _SharedPreferencesTestBackend
      ? (_backend as _SharedPreferencesTestBackend).coordinationKey
      : _backend;

  Future<String?> read({
    required String key,
    String? legacyPreferencesKey,
  }) async {
    final protectedValue = await _backend.read(key);
    if (protectedValue != null) return protectedValue;

    if (legacyPreferencesKey == null) return null;
    final preferences = await SharedPreferences.getInstance();
    final legacyValue = preferences.getString(legacyPreferencesKey);
    if (legacyValue == null) return null;

    await _backend.write(key, legacyValue);
    final verified = await _backend.read(key);
    if (verified != legacyValue) {
      throw StateError('Protected local-data migration verification failed');
    }
    await preferences.remove(legacyPreferencesKey);
    return legacyValue;
  }

  Future<void> write({
    required String key,
    required String value,
  }) =>
      _backend.write(key, value);

  Future<void> delete(String key) => _backend.delete(key);
}
