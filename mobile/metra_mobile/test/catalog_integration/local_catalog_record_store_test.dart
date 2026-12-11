import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  MetraLocalSecureStore.useSharedPreferencesForTesting();
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Each test owns an isolated legacy-preferences snapshot. The secure-store
    // adapter consults this key only for its one-time migration path.
    SharedPreferences.setMockInitialValues({});
    LocalCatalogRecordStore.resetForTesting();
  });

  test('flush confirms a durable catalogue snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    await store.ensureLoaded();
    final record = store.upsert(
      stationId: 'station-flush',
      formType: 'rainfall',
      values: const {'amount': 4},
    );

    expect(await store.flush(), isTrue);
    expect(store.lastPersistError, isNull);
    final prefs = await SharedPreferences.getInstance();
    final rows = jsonDecode(
      prefs.getString('metra2027.local_catalog_records.v1')!,
    ) as List;
    expect(
      rows.cast<Map<String, dynamic>>().any((row) => row['id'] == record.id),
      isTrue,
    );
  });

  test('flush returns false when protected persistence fails', () async {
    final backend = _FailingCatalogueBackend();
    final store = LocalCatalogRecordStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-no-disk',
      formType: 'soil',
      values: const {'depth': 20},
    );

    expect(await store.flush(), isFalse);
    expect(store.lastPersistError, isNotNull);
  });

  test('retryLoad does not treat a persistence write failure as a load failure', () async {
    final backend = _FailingCatalogueBackend();
    final store = LocalCatalogRecordStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-write-failure',
      formType: 'soil',
      values: const {'depth': 10},
    );
    await store.flush();
    final readsBeforeRetry = backend.readAttempts;

    await store.retryLoad();

    expect(backend.readAttempts, readsBeforeRetry);
    expect(store.lastPersistError, isNotNull);
  });

  test('secure catalogue load can recover after a transient read failure', () async {
    final backend = _RecoveringCatalogueBackend();
    final store = LocalCatalogRecordStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    await store.ensureLoaded();
    expect(store.lastPersistError, isNotNull);

    final report = await store.retryLoad();

    expect(report.loaded, 0);
    expect(store.lastPersistError, isNull);
    expect(backend.readAttempts, 2);
  });

  test('padded active account identity fails closed', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey(' account-a ');
    await store.ensureLoaded();

    expect(store.activeAccountKey, isNull);
    final record = store.upsert(
      id: 'anonymous-after-invalid-scope',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {'amount': 2},
    );
    expect(record.accountKey, isNull);
  });

  test('malformed disk JSON is counted as corrupt exactly once', () async {
    SharedPreferences.setMockInitialValues({
      'metra2027.local_catalog_records.v1': '{malformed',
    });
    final store = LocalCatalogRecordStore.forTesting();

    final report = await store.ensureLoaded();

    expect(report.loaded, 0);
    expect(report.skippedCorrupt, 1);
    expect(store.lastSkippedCorrupt, 1);
  });

  test('JSON null disk payload is counted as corrupt and not trusted', () async {
    SharedPreferences.setMockInitialValues({
      'metra2027.local_catalog_records.v1': 'null',
    });
    final store = LocalCatalogRecordStore.forTesting();

    final report = await store.ensureLoaded();

    expect(report.loaded, 0);
    expect(report.skippedCorrupt, 1);
    expect(store.lastSkippedCorrupt, 1);
  });

  test('partial import reports malformed rows alongside valid records', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.instance;
    await store.ensureLoaded();

    final valid = LocalCatalogRecord(
      id: 'valid-1',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {'observationDate': '2026-11-27'},
      createdAt: DateTime.utc(2026, 11, 27),
      updatedAt: DateTime.utc(2026, 11, 27),
    );

    final result = store.importJson(
      jsonEncode([valid.toJson(), {'id': 'malformed'}]),
    );

    expect(result['added'], 1);
    expect(result['corrupt'], 1);
    expect(store.getById('valid-1'), isNotNull);
  });
  test('envelope import reports malformed rows alongside valid records', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    await store.ensureLoaded();

    final valid = LocalCatalogRecord(
      id: 'envelope-valid',
      stationId: 'station-1',
      formType: 'soil',
      values: const {'depth': 20},
      createdAt: DateTime.utc(2026, 11, 27),
      updatedAt: DateTime.utc(2026, 11, 27),
    );
    final envelope = LocalCatalogExportEnvelope(
      exportedAt: DateTime.utc(2026, 11, 27),
      records: [valid],
    ).toJson();
    envelope['records'] = [valid.toJson(), {'id': 'malformed'}];
    envelope['recordCount'] = 2;

    final result = store.importJson(jsonEncode(envelope));

    expect(result['added'], 1);
    expect(result['corrupt'], 1);
    expect(store.getById('envelope-valid'), isNotNull);
  });

  test('malformed non-string record keys are rejected without throwing', () {
    final malformed = <Object, Object?>{7: 'unexpected-key'};
    expect(LocalCatalogRecord.tryParse(malformed), isNull);
  });


  test('duplicate persisted record ids across accounts are quarantined', () async {
    final accountA = LocalCatalogRecord(
      id: 'catalog-collision',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {'amount': 10},
      createdAt: DateTime.utc(2026, 11, 20),
      updatedAt: DateTime.utc(2026, 11, 20),
      accountKey: 'account-a',
    );
    final accountB = LocalCatalogRecord(
      id: 'catalog-collision',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {'amount': 99},
      createdAt: DateTime.utc(2026, 11, 22),
      updatedAt: DateTime.utc(2026, 11, 22),
      accountKey: 'account-b',
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.local_catalog_records.v1':
          jsonEncode([accountA.toJson(), accountB.toJson()]),
    });

    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('account-a');
    final report = await store.ensureLoaded();

    expect(report.loaded, 0);
    expect(report.skippedCorrupt, 1);
    expect(store.getById('catalog-collision'), isNull);
    expect(store.lastPersistError, contains('سجلات كتالوج متعارضة'));

    store.setActiveAccountKey('account-b');
    expect(store.getById('catalog-collision'), isNull);
    await store.flushForTesting();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.local_catalog_records.v1');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!), hasLength(2));
  });

  test('import cannot overwrite records owned by a different account', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    await store.ensureLoaded();

    store.setActiveAccountKey('account-a');
    final original = store.upsert(
      id: 'owned-record',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {'amount': 12},
    );
    await store.flushForTesting();

    store.setActiveAccountKey('account-b');
    final result = store.importJson(
      jsonEncode([original.copyWith(values: const {'amount': 99}).toJson()]),
      overwriteExisting: true,
    );

    expect(result['added'], 0);
    expect(result['updated'], 0);
    expect(result['skipped'], 1);
    expect(store.getById('owned-record'), isNull);
    expect(store.count, 0);
  });


  test('signed-in account cannot import unassigned quarantine records', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    await store.ensureLoaded();

    final quarantined = LocalCatalogRecord(
      id: 'legacy-unassigned',
      stationId: 'station-legacy',
      formType: 'hourly',
      values: const {'temperature': 8},
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );

    store.setActiveAccountKey('account-a');
    final result = store.importJson(jsonEncode([quarantined.toJson()]));

    expect(result['added'], 0);
    expect(result['updated'], 0);
    expect(result['skipped'], 1);
    expect(store.getById('legacy-unassigned'), isNull);
    expect(store.listUnassigned(), isEmpty);
    expect(store.count, 0);
  });

}

class _FailingCatalogueBackend implements MetraLocalSecureBackend {
  int readAttempts = 0;
  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async {
    readAttempts++;
    return null;
  }

  @override
  Future<void> write(String key, String value) async {
    throw StateError('simulated secure storage failure');
  }
}

class _RecoveringCatalogueBackend implements MetraLocalSecureBackend {
  int readAttempts = 0;

  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async {
    readAttempts++;
    if (readAttempts == 1) throw StateError('temporary secure-store failure');
    return null;
  }

  @override
  Future<void> write(String key, String value) async {}
}
