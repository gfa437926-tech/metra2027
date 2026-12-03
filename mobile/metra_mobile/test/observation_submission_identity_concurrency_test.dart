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

}
