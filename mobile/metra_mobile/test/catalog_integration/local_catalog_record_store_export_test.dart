import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalCatalogRecordStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('export-test-account');
    await store.ensureLoaded();
  });


  test('import rejects padded persisted account identifiers', () async {
    final result = store.importJson('''
[
  {
    "id": "local-rainfall-padded-account",
    "stationId": "station-export",
    "formType": "rainfall",
    "accountKey": " export-test-account ",
    "values": {"rainAmount": "12"},
    "createdAt": "2026-12-08T08:00:00.000Z",
    "updatedAt": "2026-12-08T08:00:00.000Z",
    "status": "localSaved",
    "schemaVersion": 1
  }
]
''');

    expect(result['added'], 0);
    expect(result['corrupt'], 1);
    expect(store.list(stationId: 'station-export'), isEmpty);
  });


  test('import rejects padded station identifiers instead of normalizing scope', () async {
    final result = store.importJson('''
[
  {
    "id": "local-rainfall-padded-station",
    "stationId": " station-export ",
    "formType": "rainfall",
    "accountKey": "export-test-account",
    "values": {"rainAmount": "12"},
    "createdAt": "2026-12-08T08:00:00.000Z",
    "updatedAt": "2026-12-08T08:00:00.000Z",
    "status": "localSaved",
    "schemaVersion": 1
  }
]
''');

    expect(result['added'], 0);
    expect(result['corrupt'], 1);
    expect(store.list(stationId: 'station-export'), isEmpty);
  });

  test('exportJson applies the same query and archive filters as the list', () async {
    store.upsert(
      stationId: 'station-export',
      formType: 'rainfall',
      values: const {'notes': 'needle in the haystack'},
    );
    store.upsert(
      stationId: 'station-export',
      formType: 'soil',
      values: const {'notes': 'unrelated observation'},
    );
    expect(await store.flush(), isTrue);

    final decoded = jsonDecode(store.exportJson(
      stationId: 'station-export',
      query: 'needle',
    )) as Map<String, dynamic>;
    final rows = decoded['records'] as List<dynamic>;

    expect(rows, hasLength(1));
    expect(rows.single['formType'], 'rainfall');
    expect(rows.single['values']['notes'], 'needle in the haystack');
  });

  test('exportJson never includes records from another station or account', () async {
    store.upsert(
      stationId: 'station-export',
      formType: 'rainfall',
      values: const {'notes': 'owned by active account'},
    );
    expect(await store.flush(), isTrue);

    store.setActiveAccountKey('different-account');
    final decoded = jsonDecode(store.exportJson(
      stationId: 'station-export',
      includeArchived: true,
    )) as Map<String, dynamic>;

    expect(decoded['records'], isEmpty);
  });

  test('backup export can be restored without overwriting existing records', () async {
    store.upsert(
      stationId: 'station-roundtrip',
      formType: 'rainfall',
      values: const {'notes': 'recoverable local row'},
    );
    expect(await store.flush(), isTrue);
    final backup = store.exportJson(stationId: 'station-roundtrip');

    await store.clearAll(persist: true);
    final restored = store.importJson(backup);
    expect(restored['added'], 1);
    expect(restored['updated'], 0);
    expect(await store.flush(), isTrue);
    expect(
      store.list(stationId: 'station-roundtrip').single.values['notes'],
      'recoverable local row',
    );

    final duplicate = store.importJson(backup);
    expect(duplicate['added'], 0);
    expect(duplicate['updated'], 0);
    expect(duplicate['skipped'], 1);
  });


  test('station-scoped restore skips records belonging to other stations', () async {
    store.upsert(
      stationId: 'station-allowed',
      formType: 'rainfall',
      values: const {'notes': 'allowed record'},
    );
    store.upsert(
      stationId: 'station-other',
      formType: 'soil',
      values: const {'notes': 'must not cross station boundary'},
    );
    expect(await store.flush(), isTrue);
    final backup = store.exportJson(includeArchived: true);

    await store.clearAll(persist: true);
    final result = store.importJson(backup, stationId: 'station-allowed');

    expect(result['added'], 1);
    expect(result['skipped'], 1);
    expect(store.list(stationId: 'station-allowed'), hasLength(1));
    expect(store.list(stationId: 'station-other'), isEmpty);
  });

}
