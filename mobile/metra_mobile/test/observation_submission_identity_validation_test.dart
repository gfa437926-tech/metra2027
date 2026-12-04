import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';

class _RecordingBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  int readCalls = 0;
  int writeCalls = 0;

  @override
  Future<String?> read(String key) async {
    readCalls++;
    return values[key];
  }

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

  test('blank identity scope is rejected before protected storage access',
      () async {
    final backend = _RecordingBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    Future<ObservationSubmissionIdentity> create({
      String account = 'account-a',
      String fingerprint = 'payload-a',
      String formType = 'hourly',
      String stationId = 'station-a',
    }) =>
        store.getOrCreate(
          accountScope: account,
          fingerprint: fingerprint,
          formType: formType,
          stationId: stationId,
        );

    await expectLater(create(account: '  '), throwsArgumentError);
    await expectLater(create(fingerprint: ''), throwsArgumentError);
    await expectLater(create(formType: '\t'), throwsArgumentError);
    await expectLater(create(stationId: ' '), throwsArgumentError);

    await expectLater(create(account: ' account-a'), throwsArgumentError);
    await expectLater(create(fingerprint: ' payload-a'), throwsArgumentError);
    await expectLater(create(formType: ' hourly'), throwsArgumentError);
    await expectLater(create(stationId: ' station-a'), throwsArgumentError);

    expect(backend.readCalls, 0);
    expect(backend.writeCalls, 0);
    expect(backend.values, isEmpty);
  });

  test('blank removal scope cannot target a shared or ambiguous identity',
      () async {
    final backend = _RecordingBackend();
    final store = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    await expectLater(
      store.remove(accountScope: '', fingerprint: 'payload-a'),
      throwsArgumentError,
    );
    await expectLater(
      store.remove(accountScope: 'account-a', fingerprint: '  '),
      throwsArgumentError,
    );
    await expectLater(
      store.remove(accountScope: ' account-a', fingerprint: 'payload-a'),
      throwsArgumentError,
    );
    await expectLater(
      store.remove(accountScope: 'account-a', fingerprint: ' payload-a'),
      throwsArgumentError,
    );

    expect(backend.readCalls, 0);
    expect(backend.writeCalls, 0);
    expect(backend.values, isEmpty);
  });
}
