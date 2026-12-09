import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalCatalogRecordStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    store = LocalCatalogRecordStore.instance;
    store.setActiveAccountKey('export-test-account');
    await store.ensureLoaded();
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
}
