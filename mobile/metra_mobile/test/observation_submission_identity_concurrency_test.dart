import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';

class _MemorySecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};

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


class _FailOnceSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  int writeCalls = 0;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writeCalls++;
    if (writeCalls == 1) {
      throw StateError('simulated secure storage write failure');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _CorruptSnapshotSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {
    'metra2027.observation_submission_identities.v1': '{corrupt-json',
  };
  int writeCalls = 0;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writeCalls++;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('concurrent identical requests share one durable retry identity', () async {
    final backend = _MemorySecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    final identities = await Future.wait(
      List.generate(
        48,
        (_) => store.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'hourly:station-a:payload-1',
          formType: 'hourly',
          stationId: 'station-a',
        ),
      ),
    );

    expect(identities, hasLength(48));
    expect(
      identities.map((identity) => identity.idempotencyKey).toSet(),
      hasLength(1),
    );
    expect(
      identities.map((identity) => identity.observedAt.toUtc()).toSet(),
      hasLength(1),
    );

    // A fresh store instance simulates flow recreation after the concurrent
    // operations have completed; the persisted identity must remain reusable.
    final restored = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    final retry = await restored.getOrCreate(
      accountScope: 'account-a',
      fingerprint: 'hourly:station-a:payload-1',
      formType: 'hourly',
      stationId: 'station-a',
    );

    expect(retry.idempotencyKey, identities.first.idempotencyKey);
    expect(retry.observedAt, identities.first.observedAt);
  });

  test('retry identities remain isolated by account and payload fingerprint',
      () async {
    final backend = _MemorySecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    final results = await Future.wait([
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      store.getOrCreate(
        accountScope: 'account-b',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-2',
        formType: 'hourly',
        stationId: 'station-a',
      ),
    ]);

    expect(
      results.map((identity) => identity.idempotencyKey).toSet(),
      hasLength(3),
    );
  });

  test('failed durable write does not publish an in-memory retry identity',
      () async {
    final backend = _FailOnceSecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    Future<ObservationSubmissionIdentity> create() => store.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'payload-write-retry',
          formType: 'hourly',
          stationId: 'station-a',
        );

    await expectLater(create(), throwsStateError);
    expect(backend.writeCalls, 1);
    expect(backend.values, isEmpty);

    final recovered = await create();
    expect(backend.writeCalls, 2);
    final snapshot = jsonDecode(
      backend.values['metra2027.observation_submission_identities.v1']!,
    ) as Map<String, dynamic>;
    final stored = snapshot.values.single as Map<String, dynamic>;
    expect(stored['idempotencyKey'], recovered.idempotencyKey);
    expect(
      DateTime.parse(stored['observedAt']).toUtc(),
      recovered.observedAt,
    );

    final restored = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    final retry = await restored.getOrCreate(
      accountScope: 'account-a',
      fingerprint: 'payload-write-retry',
      formType: 'hourly',
      stationId: 'station-a',
    );
    expect(retry.idempotencyKey, recovered.idempotencyKey);
  });

  test('corrupt persisted retry identity snapshot fails closed without overwrite',
      () async {
    final backend = _CorruptSnapshotSecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    await expectLater(
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      throwsFormatException,
    );

    expect(backend.writeCalls, 0);
    expect(backend.values['metra2027.observation_submission_identities.v1'],
        '{corrupt-json');

    await expectLater(
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      throwsStateError,
    );
    expect(backend.writeCalls, 0);
    expect(backend.values['metra2027.observation_submission_identities.v1'],
        '{corrupt-json');
  });


  test(
    'separate store instances serialize shared protected snapshot updates',
    () async {
      final backend = _MemorySecureBackend();
      final firstStore = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );
      final secondStore = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );

      final results = await Future.wait([
        firstStore.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'same-payload',
          formType: 'hourly',
          stationId: 'station-a',
        ),
        secondStore.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'same-payload',
          formType: 'hourly',
          stationId: 'station-a',
        ),
      ]);

      expect(results[0].idempotencyKey, results[1].idempotencyKey);
      expect(results[0].observedAt, results[1].observedAt);

      final snapshot = jsonDecode(
        backend.values['metra2027.observation_submission_identities.v1']!,
      ) as Map<String, dynamic>;
      expect(snapshot, hasLength(1));
    },
  );


  test(
    'separate stores preserve unrelated identities across refresh and remove',
    () async {
      final backend = _MemorySecureBackend();
      final firstStore = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );
      final secondStore = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );

      final first = await firstStore.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-a',
        formType: 'hourly',
        stationId: 'station-a',
      );
      final second = await secondStore.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-b',
        formType: 'hourly',
        stationId: 'station-a',
      );
      final third = await firstStore.getOrCreate(
        accountScope: 'account-b',
        fingerprint: 'payload-c',
        formType: 'daily',
        stationId: 'station-b',
      );

      var snapshot = jsonDecode(
        backend.values['metra2027.observation_submission_identities.v1']!,
      ) as Map<String, dynamic>;
      expect(snapshot, hasLength(3));

      await secondStore.remove(
        accountScope: 'account-a',
        fingerprint: 'payload-a',
      );

      snapshot = jsonDecode(
        backend.values['metra2027.observation_submission_identities.v1']!,
      ) as Map<String, dynamic>;
      expect(snapshot, hasLength(2));
      expect(
        snapshot.values.map((value) =>
            (value as Map<String, dynamic>)['idempotencyKey']),
        containsAll([second.idempotencyKey, third.idempotencyKey]),
      );
      expect(
        snapshot.values.map((value) =>
            (value as Map<String, dynamic>)['idempotencyKey']),
        isNot(contains(first.idempotencyKey)),
      );
    },
  );


  test('identity creation rejects anonymous or malformed scopes before storage writes',
      () async {
    final backend = _MemorySecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    Future<ObservationSubmissionIdentity> create({
      String account = 'account-a',
      String fingerprint = 'payload',
      String type = 'hourly',
      String station = 'station-a',
    }) => store.getOrCreate(
          accountScope: account,
          fingerprint: fingerprint,
          formType: type,
          stationId: station,
        );

    await expectLater(create(account: ''), throwsArgumentError);
    await expectLater(create(account: ' account-a '), throwsArgumentError);
    await expectLater(create(fingerprint: '   '), throwsArgumentError);
    await expectLater(create(type: 'unknown'), throwsArgumentError);
    await expectLater(create(station: ' station-a '), throwsArgumentError);
    expect(backend.values, isEmpty);
  });

  test('identity key exceeding server limit is rejected before persistence',
      () async {
    final backend = _MemorySecureBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    await expectLater(
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-long-station',
        formType: 'hourly',
        stationId: List.filled(120, 's').join(),
      ),
      throwsArgumentError,
    );
    expect(backend.values, isEmpty);
  });

  test('syntactically valid snapshot with oversized retry key fails closed without overwrite', () async {
    final backend = _MemorySecureBackend();
    backend.values['metra2027.observation_submission_identities.v1'] =
        jsonEncode({
      '["account-a","payload-1"]': {
        'idempotencyKey': List.filled(129, 'x').join(),
        'observedAt': '2026-12-06T00:00:00.000Z',
      },
    });
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    final original = backend.values['metra2027.observation_submission_identities.v1'];

    await expectLater(
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      throwsFormatException,
    );
    expect(backend.values['metra2027.observation_submission_identities.v1'], original);
    await expectLater(
      store.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-1',
        formType: 'hourly',
        stationId: 'station-a',
      ),
      throwsStateError,
    );
    expect(backend.values['metra2027.observation_submission_identities.v1'], original);
  });

  test('stored retry keys with padding or control characters fail closed', () async {
    for (final invalidKey in [' padded-key ', 'bad\nkey', 'bad\u0000key']) {
      final backend = _MemorySecureBackend();
      backend.values['metra2027.observation_submission_identities.v1'] =
          jsonEncode({
        '["account-a","payload-1"]': {
          'idempotencyKey': invalidKey,
          'observedAt': '2026-12-06T00:00:00.000Z',
        },
      });
      final store = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );
      final original =
          backend.values['metra2027.observation_submission_identities.v1'];

      await expectLater(
        store.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'payload-1',
          formType: 'hourly',
          stationId: 'station-a',
        ),
        throwsFormatException,
      );
      expect(
        backend.values['metra2027.observation_submission_identities.v1'],
        original,
      );
    }
  });

  test('malformed persisted scope keys fail closed without rewriting snapshot', () async {
    for (final invalidScopeKey in [
      'not-json',
      jsonEncode(['account-a']),
      jsonEncode([' account-a ', 'payload-1']),
      jsonEncode(['account-a', '   ']),
      jsonEncode(['account-a', ' payload-1 ']),
      '[ "account-a", "payload-1" ]',
      jsonEncode(['account-a', 'payload-1', 'extra']),
    ]) {
      final backend = _MemorySecureBackend();
      backend.values['metra2027.observation_submission_identities.v1'] =
          jsonEncode({
        invalidScopeKey: {
          'idempotencyKey': 'hourly-station-a-123',
          'observedAt': '2026-12-06T00:00:00.000Z',
        },
      });
      final store = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      );
      final original =
          backend.values['metra2027.observation_submission_identities.v1'];

      await expectLater(
        store.getOrCreate(
          accountScope: 'account-a',
          fingerprint: 'payload-1',
          formType: 'hourly',
          stationId: 'station-a',
        ),
        throwsFormatException,
      );
      expect(
        backend.values['metra2027.observation_submission_identities.v1'],
        original,
      );
    }
  });

}
