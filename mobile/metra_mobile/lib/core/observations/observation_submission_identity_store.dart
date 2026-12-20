import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import '../security/metra_local_secure_store.dart';

/// Durable retry identity for observation submissions.
///
/// The complete fingerprint and retry key are stored only in the protected
/// local store. No server contract or database schema is changed here.
class ObservationSubmissionIdentity {
  const ObservationSubmissionIdentity({
    required this.idempotencyKey,
    required this.observedAt,
  });

  final String idempotencyKey;
  final DateTime observedAt;
}

class ObservationSubmissionIdentityStore {
  static final ObservationSubmissionIdentityStore instance =
      ObservationSubmissionIdentityStore();

  ObservationSubmissionIdentityStore({
    MetraLocalSecureStore? secureStore,
  }) : _secureStore = secureStore ?? MetraLocalSecureStore.instance;

  static const _storageKey = 'metra2027.observation_submission_identities.v1';

  // Serialize read-modify-write transactions per protected backend. Multiple
  // store instances sharing one backend must not overwrite each other's
  // entries, while independent test/device stores must not share a Future
  // owned by another fake-async zone.
  static final Map<Object, Future<void>> _transactionTails =
      HashMap<Object, Future<void>>.identity();

  MetraLocalSecureStore _secureStore;
  final Map<String, ObservationSubmissionIdentity> _entries = {};

  /// Test-only observer for locating waits in the durable identity transaction.
  static void Function(String phase)? phaseObserverForTesting;

  static void _tracePhase(String phase) {
    phaseObserverForTesting?.call(phase);
  }
  Future<void>? _loadFuture;
  bool _trusted = true;

  /// Test-only: clear in-memory state so suites do not leak untrusted flags.
  void resetForTesting({MetraLocalSecureStore? secureStore}) {
    // Widget tests create a fresh secure-store adapter in each fake-async
    // zone. Rebind the singleton as well as clearing its transaction tail;
    // otherwise it can keep using an adapter captured by an earlier test.
    _secureStore = secureStore ?? MetraLocalSecureStore.instance;
    _transactionTails.clear();
    _entries.clear();
    _trusted = true;
    _loadFuture = null;
  }

  Future<T> _serialized<T>(Future<T> Function() action) async {
    _tracePhase('identity-queue:wait');
    final coordinationKey = _secureStore.coordinationKey;
    final previous =
        _transactionTails[coordinationKey] ?? Future<void>.value();
    final release = Completer<void>();
    _transactionTails[coordinationKey] = release.future;
    await previous;
    _tracePhase('identity-queue:acquired');
    try {
      final result = await action();
      _tracePhase('identity-queue:action-done');
      return result;
    } finally {
      release.complete();
      if (identical(_transactionTails[coordinationKey], release.future)) {
        _transactionTails.remove(coordinationKey);
      }
      _tracePhase('identity-queue:released');
    }
  }

  Future<void> _ensureLoaded() {
    if (_loadFuture != null) return _loadFuture!;
    final future = () async {
      try {
        _tracePhase('identity-read:start');
        final raw = await _secureStore.read(key: _storageKey);
        _tracePhase('identity-read:done');
        if (raw == null || raw.isEmpty) return;
        final decoded = jsonDecode(raw);
        if (decoded is! Map) {
          throw const FormatException('Invalid submission identity snapshot');
        }
        for (final entry in decoded.entries) {
          if (entry.key is! String || entry.value is! Map) {
            throw const FormatException('Invalid submission identity entry');
          }
          final scopeParts = jsonDecode(entry.key as String);
          if (scopeParts is! List ||
              scopeParts.length != 2 ||
              scopeParts[0] is! String ||
              (scopeParts[0] as String).isEmpty ||
              scopeParts[0] != (scopeParts[0] as String).trim() ||
              scopeParts[1] is! String ||
              (scopeParts[1] as String).trim().isEmpty ||
              scopeParts[1] != (scopeParts[1] as String).trim() ||
              jsonEncode(scopeParts) != entry.key) {
            throw const FormatException('Invalid submission identity scope');
          }
          final value = Map<String, dynamic>.from(entry.value as Map);
          final key = value['idempotencyKey'];
          final observedAtRaw = value['observedAt'];
          final observedAt = observedAtRaw is String
              ? DateTime.tryParse(observedAtRaw)
              : null;
          if (key is! String ||
              key.isEmpty ||
              key != key.trim() ||
              key.length > 128 ||
              key.codeUnits.any((unit) => unit < 0x20 || unit == 0x7f) ||
              observedAt == null) {
            throw const FormatException('Incomplete submission identity');
          }
          _entries[entry.key as String] = ObservationSubmissionIdentity(
            idempotencyKey: key,
            observedAt: observedAt.toUtc(),
          );
        }
      } catch (_) {
        _trusted = false;
        rethrow;
      }
    }();
    _loadFuture = future;
    return future;
  }

  /// Reload the durable snapshot inside the global transaction lock.
  ///
  /// Each instance has its own in-memory map, so retaining that map between
  /// transactions can overwrite entries written by another instance.
  Future<void> _refreshFromStorage() async {
    _entries.clear();
    _loadFuture = null;
    await _ensureLoaded();
  }

  String _entryKey({
    required String accountScope,
    required String fingerprint,
  }) =>
      jsonEncode([accountScope, fingerprint]);

  Future<ObservationSubmissionIdentity> getOrCreate({
    required String accountScope,
    required String fingerprint,
    required String formType,
    required String stationId,
  }) =>
      _serialized(() async {
        // Never persist retry identities in an anonymous or ambiguous scope.
        // Keep these checks aligned with the supported server observation types.
        if (accountScope.trim().isEmpty || accountScope != accountScope.trim()) {
          throw ArgumentError.value(accountScope, 'accountScope');
        }
        if (fingerprint.trim().isEmpty) {
          throw ArgumentError.value(fingerprint, 'fingerprint');
        }
        if (stationId.trim().isEmpty || stationId != stationId.trim()) {
          throw ArgumentError.value(stationId, 'stationId');
        }
        if (!const {'daily', 'hourly', 'phenomenon'}.contains(formType) ||
            formType != formType.trim()) {
          throw ArgumentError.value(formType, 'formType');
        }
        if (!_trusted) {
          throw StateError('Protected submission identity storage is untrusted');
        }
        await _refreshFromStorage();
        final entryKey = _entryKey(
          accountScope: accountScope,
          fingerprint: fingerprint,
        );
        final existing = _entries[entryKey];
        if (existing != null) return existing;

        final now = DateTime.now().toUtc();
        final idempotencyKey = <String>[
          formType,
          stationId,
          now.microsecondsSinceEpoch.toString(),
        ].join('-');
        // The API rejects keys longer than 128 characters. Fail locally
        // before persisting an identity that can never be submitted.
        if (idempotencyKey.length > 128) {
          throw ArgumentError.value(stationId, 'stationId',
              'Generated idempotency key exceeds the server limit');
        }
        final created = ObservationSubmissionIdentity(
          idempotencyKey: idempotencyKey,
          observedAt: now,
        );
        final next = Map<String, Object?>.fromEntries(
          _entries.entries.map((entry) => MapEntry(entry.key, {
                'idempotencyKey': entry.value.idempotencyKey,
                'observedAt': entry.value.observedAt.toUtc().toIso8601String(),
              })),
        );
        next[entryKey] = {
          'idempotencyKey': created.idempotencyKey,
          'observedAt': created.observedAt.toIso8601String(),
        };
        _tracePhase('identity-write:start');
        await _secureStore.write(key: _storageKey, value: jsonEncode(next));
        _tracePhase('identity-write:done');
        _entries[entryKey] = created;
        return created;
      });

  Future<void> remove({
    required String accountScope,
    required String fingerprint,
  }) =>
      _serialized(() async {
        if (!_trusted) {
          throw StateError('Protected submission identity storage is untrusted');
        }
        await _refreshFromStorage();
        final entryKey = _entryKey(
          accountScope: accountScope,
          fingerprint: fingerprint,
        );
        if (!_entries.containsKey(entryKey)) return;
        final next = Map<String, Object?>.fromEntries(
          _entries.entries
              .where((entry) => entry.key != entryKey)
              .map((entry) => MapEntry(entry.key, {
                    'idempotencyKey': entry.value.idempotencyKey,
                    'observedAt':
                        entry.value.observedAt.toUtc().toIso8601String(),
                  })),
        );
        await _secureStore.write(key: _storageKey, value: jsonEncode(next));
        _entries.remove(entryKey);
      });
}
