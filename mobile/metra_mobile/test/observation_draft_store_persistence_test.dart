import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';


class _ToggleSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('simulated protected-store write failure');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _BlockingSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {};
  final writeStarted = Completer<void>();
  final releaseWrite = Completer<void>();
  bool blockNextWrite = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (blockNextWrite) {
      blockNextWrite = false;
      writeStarted.complete();
      await releaseWrite.future;
    }
    if (failWrites) throw StateError('simulated queued write failure');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('failed durable clear restores draft and reports incomplete cleanup', () async {
    final backend = _ToggleSecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await store.ensureLoaded();
    store.save(
      stationId: 'station-durable-clear',
      formType: 'hourly',
      values: const {'temperature': 22},
    );
    await store.flush();
    expect(store.isPersistenceHealthy, isTrue);

    backend.failWrites = true;
    final cleared = await store.clearForAccountAndFlush(
      'station-durable-clear',
      'hourly',
      accountKey: 'account-A',
    );

    expect(cleared, isFalse);
    expect(store.get('station-durable-clear', 'hourly')?.values['temperature'], 22);
    expect(store.isPersistenceHealthy, isFalse);
    expect(backend.values['metra2027.observation_drafts.v2'], isNotNull);
  });

  test('successful durable clear removes draft from protected snapshot', () async {
    final backend = _ToggleSecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await store.ensureLoaded();
    store.save(
      stationId: 'station-durable-clear-success',
      formType: 'daily',
      values: const {'rainfall': 5},
    );
    await store.flush();

    final cleared = await store.clearForAccountAndFlush(
      'station-durable-clear-success',
      'daily',
      accountKey: 'account-A',
    );

    expect(cleared, isTrue);
    expect(store.get('station-durable-clear-success', 'daily'), isNull);
    expect(jsonDecode(backend.values['metra2027.observation_drafts.v2']!), isEmpty);
  });

  test(
    'expected nested secret fields do not prevent clearing the sanitized draft',
    () async {
      final backend = _ToggleSecureBackend();
      final store = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await store.ensureLoaded();
      store.save(
        stationId: 'station-sanitized-expected-clear',
        formType: 'hourly',
        values: const {
          'temperature': 17,
          'metadata': {
            'quality': 'verified',
            'access_token': 'must-not-persist',
            'samples': [
              {'value': 4, 'refresh_token': 'must-not-persist-either'},
            ],
          },
        },
      );
      await store.flush();

      final cleared = await store.clearForAccountAndFlush(
        'station-sanitized-expected-clear',
        'hourly',
        accountKey: 'account-A',
        expectedValues: const {
          'temperature': 17,
          'metadata': {
            'quality': 'verified',
            'access_token': 'accepted-request-secret',
            'samples': [
              {'value': 4, 'refresh_token': 'accepted-request-secret-too'},
            ],
          },
        },
      );

      expect(cleared, isTrue);
      expect(store.get('station-sanitized-expected-clear', 'hourly'), isNull);
      expect(
        jsonDecode(backend.values['metra2027.observation_drafts.v2']!),
        isEmpty,
      );
    },
  );

  test('durable submit clear preserves a newer draft with different values', () async {
    final backend = _ToggleSecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await store.ensureLoaded();
    store.save(
      stationId: 'station-submit-newer-draft',
      formType: 'hourly',
      values: const {'temperature': 22},
    );
    await store.flush();

    final cleared = await store.clearForAccountAndFlush(
      'station-submit-newer-draft',
      'hourly',
      accountKey: 'account-A',
      expectedValues: const {'temperature': 21},
    );

    expect(cleared, isFalse);
    expect(
      store.get('station-submit-newer-draft', 'hourly')?.values['temperature'],
      22,
    );
    final persisted = jsonDecode(
      backend.values['metra2027.observation_drafts.v2']!,
    ) as Map<String, dynamic>;
    expect(
      persisted['account-A::station-submit-newer-draft::hourly']['values']
          ['temperature'],
      22,
    );
  });

  test(
    'submit clear preserves a newer persisted draft from another store instance',
    () async {
      final backend = _ToggleSecureBackend();
      final stale = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await stale.ensureLoaded();
      stale.save(
        stationId: 'station-cross-store-submit',
        formType: 'hourly',
        values: const {'temperature': 21},
      );
      await stale.flush();

      final writer = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await writer.ensureLoaded();
      writer.save(
        stationId: 'station-cross-store-submit',
        formType: 'hourly',
        values: const {'temperature': 23},
      );
      await writer.flush();

      final cleared = await stale.clearForAccountAndFlush(
        'station-cross-store-submit',
        'hourly',
        accountKey: 'account-A',
        expectedValues: const {'temperature': 21},
      );

      expect(cleared, isFalse);
      expect(
        stale.get('station-cross-store-submit', 'hourly')?.values['temperature'],
        23,
      );
      final restored = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await restored.ensureLoaded();
      expect(
        restored.get('station-cross-store-submit', 'hourly')?.values['temperature'],
        23,
      );
    },
  );

  test(
    'legacy nested secret fields are removed and rewritten on restore',
    () async {
      final backend = _ToggleSecureBackend();
      const storageKey = 'metra2027.observation_drafts.v2';
      backend.values[storageKey] = jsonEncode({
        'account-A::station-nested-secret::hourly': {
          'stationId': 'station-nested-secret',
          'formType': 'hourly',
          'savedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
          'accountKey': 'account-A',
          'values': {
            'temperature': 18,
            'metadata': {
              'quality': 'verified',
              'session_token': 'legacy-secret',
              'samples': [
                {'value': 3, 'jwt': 'legacy-secret-too'},
              ],
            },
          },
        },
      });

      final store = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await store.ensureLoaded();
      await store.flush();

      final values = store.get('station-nested-secret', 'hourly')!.values;
      final metadata = values['metadata'] as Map;
      expect(metadata['quality'], 'verified');
      expect(metadata.containsKey('session_token'), isFalse);
      expect(((metadata['samples'] as List).single as Map).containsKey('jwt'),
          isFalse);

      final snapshot = jsonDecode(backend.values[storageKey]!) as Map;
      final savedValues =
          (snapshot['account-A::station-nested-secret::hourly'] as Map)['values']
              as Map;
      final savedMetadata = savedValues['metadata'] as Map;
      expect(savedMetadata.containsKey('session_token'), isFalse);
      expect(((savedMetadata['samples'] as List).single as Map).containsKey('jwt'),
          isFalse);
    },
  );

  test(
    'persisted clear all removes drafts written by another store after stale load',
    () async {
      final backend = _ToggleSecureBackend();
      final stale = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await stale.ensureLoaded();

      final writer = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await writer.ensureLoaded();
      writer.save(
        stationId: 'station-cross-store-clear-all',
        formType: 'hourly',
        values: const {'temperature': 24},
      );
      await writer.flush();

      // The stale instance has no in-memory copy of this newly written row.
      expect(stale.draftCount, 0);
      stale.clearAll(persist: true);
      await stale.flush();

      final restored = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await restored.ensureLoaded();
      expect(restored.draftCount, 0);
      expect(
        jsonDecode(backend.values['metra2027.observation_drafts.v2']!),
        isEmpty,
      );
    },
  );

  test(
    'new draft saved by another store while clear all is pending survives',
    () async {
      final backend = _BlockingSecureBackend();
      final clearingStore = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await clearingStore.ensureLoaded();
      clearingStore.save(
        stationId: 'station-clear-all-old',
        formType: 'hourly',
        values: const {'temperature': 19},
      );
      await clearingStore.flush();

      final writingStore = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await writingStore.ensureLoaded();

      backend.blockNextWrite = true;
      clearingStore.clearAll(persist: true);
      await backend.writeStarted.future;

      // This save is newer than the clear-all tombstone and is queued behind
      // its protected-store transaction by the shared persistence queue.
      writingStore.save(
        stationId: 'station-clear-all-new',
        formType: 'daily',
        values: const {'rainfall': 7},
      );
      backend.releaseWrite.complete();
      await clearingStore.flush();
      await writingStore.flush();

      final restored = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: backend),
      )..setActiveAccountKey('account-A');
      await restored.ensureLoaded();
      expect(restored.get('station-clear-all-old', 'hourly'), isNull);
      expect(
        restored.get('station-clear-all-new', 'daily')?.values['rainfall'],
        7,
      );
    },
  );

  test('saving before initial load preserves unrelated persisted drafts', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-old',
      formType: 'hourly',
      values: const {'temperature': 14},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-old::hourly': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.save(
      stationId: 'station-new',
      formType: 'daily',
      values: const {'rainfall': 3},
    );
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    expect(raw, isNotNull);
    final persisted = jsonDecode(raw!) as Map<String, dynamic>;
    expect(persisted, contains('station-old::hourly'));
    expect(persisted, contains('station-new::daily'));
  });
  test('clearing before initial load removes the persisted draft', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-clear',
      formType: 'hourly',
      values: const {'temperature': 18},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-clear::hourly': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.clear('station-clear', 'hourly');
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!), isEmpty);
    expect(store.get('station-clear', 'hourly'), isNull);
  });

  test('clearing a station before initial load removes its persisted drafts', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-clear-all',
      formType: 'daily',
      values: const {'rainfall': 8},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-clear-all::daily': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.clearStation('station-clear-all');
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!), isEmpty);
    expect(store.draftsForStation('station-clear-all'), isEmpty);
  });

  test('clear all before initial load removes the persisted snapshot', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-clear-everything',
      formType: 'daily',
      values: const {'rainfall': 8},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-clear-everything::daily': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.clearAll(persist: true);
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!), isEmpty);
    expect(store.draftCount, 0);
  });

  test('saving empty values before initial load persists a clear', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-empty-save',
      formType: 'hourly',
      values: const {'temperature': 19},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-empty-save::hourly': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.save(
      stationId: 'station-empty-save',
      formType: 'hourly',
      values: const {},
    );
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    expect(raw, isNotNull);
    expect(jsonDecode(raw!), isEmpty);
    expect(store.get('station-empty-save', 'hourly'), isNull);
  });

  test('a save made after early station clear is preserved', () async {
    final oldDraft = ObservationDraft(
      stationId: 'station-clear-then-save',
      formType: 'hourly',
      values: const {'temperature': 12},
      savedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 2)),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-clear-then-save::hourly': oldDraft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    store.clearStation('station-clear-then-save');
    store.save(
      stationId: 'station-clear-then-save',
      formType: 'hourly',
      values: const {'temperature': 24},
    );
    await store.ensureLoaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(
      store.get('station-clear-then-save', 'hourly')?.values['temperature'],
      24,
    );
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('metra2027.observation_drafts.v2');
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    expect(
      decoded['station-clear-then-save::hourly']['values']['temperature'],
      24,
    );
  });


  test('legacy v1 draft payload is migrated even when a v2 payload exists', () async {
    final v2Draft = ObservationDraft(
      stationId: 'station-current',
      formType: 'daily',
      values: const {'rainfall': 4},
      savedAt: DateTime.utc(2026, 11, 27),
    );
    final v1Draft = ObservationDraft(
      stationId: 'station-legacy',
      formType: 'hourly',
      values: const {'temperature': 11},
      savedAt: DateTime.utc(2026, 11, 26),
    );
    SharedPreferences.setMockInitialValues({
      'metra2027.observation_drafts.v2': jsonEncode({
        'station-current::daily': v2Draft.toJson(),
      }),
      'metra2027.observation_drafts.v1': jsonEncode({
        'station-legacy::hourly': v1Draft.toJson(),
      }),
    });

    final store = ObservationDraftStore.forTesting();
    await store.ensureLoaded();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('metra2027.observation_drafts.v1'), isNull);
    expect(
      prefs.getString('metra2027.observation_drafts.v2.legacy.v1'),
      isNotNull,
    );
    expect(store.get('station-current', 'daily')?.values['rainfall'], 4);
  });


  test('newer draft survives a durable clear already in flight', () async {
    final backend = _BlockingSecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await store.ensureLoaded();
    store.save(
      stationId: 'station-clear-race',
      formType: 'hourly',
      values: const {'temperature': 20},
    );
    await store.flush();

    backend.blockNextWrite = true;
    final clearing = store.clearForAccountAndFlush(
      'station-clear-race',
      'hourly',
      accountKey: 'account-A',
    );
    await backend.writeStarted.future;

    store.save(
      stationId: 'station-clear-race',
      formType: 'hourly',
      values: const {'temperature': 29},
    );
    backend.releaseWrite.complete();

    final cleared = await clearing;
    await store.flush();

    expect(cleared, isFalse);
    expect(
      store.get('station-clear-race', 'hourly')?.values['temperature'],
      29,
    );
    final persisted = jsonDecode(
      backend.values['metra2027.observation_drafts.v2']!,
    ) as Map<String, dynamic>;
    expect(
      persisted['account-A::station-clear-race::hourly']['values']
          ['temperature'],
      29,
    );
  });


  test('durable clear waits for a superseding queued write to finish', () async {
    final backend = _BlockingSecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await store.ensureLoaded();
    store.save(
      stationId: 'station-queued-clear',
      formType: 'hourly',
      values: const {'temperature': 20},
    );
    await store.flush();

    backend.blockNextWrite = true;
    final clearing = store.clearForAccountAndFlush(
      'station-queued-clear',
      'hourly',
      accountKey: 'account-A',
    );
    await backend.writeStarted.future;

    // An unrelated write advances the generation and queues behind the
    // blocked deletion. Both writes then fail after the queue is released.
    backend.failWrites = true;
    store.save(
      stationId: 'station-unrelated-queued-write',
      formType: 'daily',
      values: const {'rainfall': 7},
    );
    backend.releaseWrite.complete();

    final cleared = await clearing;
    await store.flush();

    expect(cleared, isFalse);
    expect(
      store.get('station-queued-clear', 'hourly')?.values['temperature'],
      20,
    );
    expect(store.isPersistenceHealthy, isFalse);
  });

  test('loaded stale store clears station drafts persisted by another instance', () async {
    final backend = _ToggleSecureBackend();
    final stale = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await stale.ensureLoaded();

    final writer = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await writer.ensureLoaded();
    writer.save(
      stationId: 'station-stale-clear',
      formType: 'hourly',
      values: const {'temperature': 23},
    );
    await writer.flush();

    stale.clearStation('station-stale-clear');
    await stale.flush();

    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await restored.ensureLoaded();
    expect(restored.get('station-stale-clear', 'hourly'), isNull);
    expect(
      (jsonDecode(backend.values['metra2027.observation_drafts.v2']!)
          as Map<String, dynamic>),
      isEmpty,
    );
  });

  test('station clear preserves a later save from another store instance', () async {
    final backend = _ToggleSecureBackend();
    final stale = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await stale.ensureLoaded();

    final writer = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await writer.ensureLoaded();
    writer.save(
      stationId: 'station-clear-newer',
      formType: 'hourly',
      values: const {'temperature': 18},
    );
    await writer.flush();

    stale.clearStation('station-clear-newer');
    writer.save(
      stationId: 'station-clear-newer',
      formType: 'hourly',
      values: const {'temperature': 31},
    );
    await Future.wait([stale.flush(), writer.flush()]);

    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await restored.ensureLoaded();
    expect(
      restored.get('station-clear-newer', 'hourly')?.values['temperature'],
      31,
    );
  });

}
