import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingWriteSecureBackend implements MetraLocalSecureBackend {
  _FailingWriteSecureBackend(this.delegate);

  final MetraLocalSecureBackend delegate;

  @override
  Future<String?> read(String key) => delegate.read(key);

  @override
  Future<void> write(String key, String value) async {
    throw StateError('secure write unavailable');
  }

  @override
  Future<void> delete(String key) => delegate.delete(key);
}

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

class _CorruptReadbackBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  bool _hasWritten = false;

  @override
  Future<String?> read(String key) async =>
      _hasWritten ? '{}' : values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
    _hasWritten = true;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _GatedSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  final Completer<void> writeStarted = Completer<void>();
  final Completer<void> writeGate = Completer<void>();

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (!writeStarted.isCompleted) writeStarted.complete();
    await writeGate.future;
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


  test('credential filtering preserves refresh-rate fields and rejects decorated tokens', () async {
    final backend = _MemorySecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();

    store.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {
        'refreshRate': 2.5,
        'refresh_rate': 3.0,
        'temperature': 21,
        'refreshToken': 'must-not-persist',
        'access_token_expires_at': 'must-not-persist',
        'passwordConfirmation': 'must-not-persist',
        'sessionId': 'must-not-persist',
      },
    );
    await store.flush();

    final saved = store.get('station-1', 'hourly');
    expect(saved?.values['refreshRate'], 2.5);
    expect(saved?.values['refresh_rate'], 3.0);
    expect(saved?.values['temperature'], 21);
    expect(saved?.values.containsKey('refreshToken'), isFalse);
    expect(saved?.values.containsKey('access_token_expires_at'), isFalse);
    expect(saved?.values.containsKey('passwordConfirmation'), isFalse);
    expect(saved?.values.containsKey('sessionId'), isFalse);
  });

  test('separate store instances preserve concurrent account-scoped drafts',
      () async {
    final backend = _MemorySecureBackend();
    final first = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final second = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');

    await Future.wait([first.ensureLoaded(), second.ensureLoaded()]);

    first.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 21},
    );
    second.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 29},
    );
    await Future.wait([first.flush(), second.flush()]);

    final accountA = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final accountB = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');
    await Future.wait([accountA.ensureLoaded(), accountB.ensureLoaded()]);

    expect(accountA.get('station-1', 'hourly')?.values['temperature'], 21);
    expect(accountB.get('station-1', 'hourly')?.values['temperature'], 29);
    expect(accountA.draftCount, 1);
    expect(accountB.draftCount, 1);
  });

  test('a blocked secure backend does not stall an independent backend queue',
      () async {
    final blockedBackend = _GatedSecureBackend();
    final independentBackend = _MemorySecureBackend();
    final blockedStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: blockedBackend),
    )..setActiveAccountKey('account-a');
    final independentStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: independentBackend),
    )..setActiveAccountKey('account-b');

    await Future.wait([
      blockedStore.ensureLoaded(),
      independentStore.ensureLoaded(),
    ]);

    blockedStore.save(
      stationId: 'station-blocked',
      formType: 'hourly',
      values: const {'temperature': 18},
    );
    await blockedBackend.writeStarted.future;

    independentStore.save(
      stationId: 'station-independent',
      formType: 'hourly',
      values: const {'temperature': 27},
    );
    await independentStore.flush().timeout(const Duration(seconds: 2));

    expect(independentStore.isPersistenceHealthy, isTrue);
    expect(independentBackend.values, contains('metra2027.observation_drafts.v2'));
    expect(blockedBackend.values, isEmpty);

    blockedBackend.writeGate.complete();
    await blockedStore.flush();
    expect(blockedStore.isPersistenceHealthy, isTrue);
  });

  test('station clear removes matching rows from the latest durable snapshot',
      () async {
    final backend = _MemorySecureBackend();
    final clearingStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final writingStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');

    await Future.wait([
      clearingStore.ensureLoaded(),
      writingStore.ensureLoaded(),
    ]);

    writingStore.save(
      stationId: 'station-to-clear',
      formType: 'daily',
      values: const {'rainfall': 4},
    );
    writingStore.save(
      stationId: 'station-to-keep',
      formType: 'daily',
      values: const {'rainfall': 8},
    );
    await writingStore.flush();

    // clearingStore loaded before the other instance wrote either record.
    clearingStore.clearStation('station-to-clear');
    await clearingStore.flush();

    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await restored.ensureLoaded();

    expect(restored.get('station-to-clear', 'daily'), isNull);
    expect(restored.get('station-to-keep', 'daily')?.values['rainfall'], 8);
  });

  test('secure persistence failure is fail-closed and keeps the draft in memory', () async {
    final backend = _MemorySecureBackend();
    final failingStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(
        backend: _FailingWriteSecureBackend(backend),
      ),
    )..setActiveAccountKey('account-a');
    await failingStore.ensureLoaded();

    failingStore.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 18, 'access_token': 'must-not-persist'},
    );
    await failingStore.flush();

    expect(failingStore.isPersistenceHealthy, isFalse);
    expect(failingStore.lastPersistError, isNotNull);
    expect(failingStore.get('station-1', 'hourly')?.values['temperature'], 18);
    expect(backend.values, isEmpty);
    expect(SharedPreferences.getInstance().then((prefs) => prefs.getString(
      'metra2027.observation_drafts.v2',
    )), completion(isNull));
  });

  test('flush rejects a draft snapshot that fails secure read-back', () async {
    final backend = _CorruptReadbackBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();

    store.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 23},
    );
    await store.flush();

    expect(store.get('station-1', 'hourly')?.values['temperature'], 23);
    expect(store.isPersistenceHealthy, isFalse);
    expect(store.lastPersistError, contains('التحقق من حفظ المسودات'));
  });

  test('claiming an unassigned draft is confirmed only after read-back', () async {
    final backend = _MemorySecureBackend();
    final legacy = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    await legacy.ensureLoaded();
    legacy.save(
      stationId: 'station-legacy',
      formType: 'daily',
      values: const {'rainfall': 6.5},
    );
    await legacy.flush();

    final claimant = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await claimant.ensureLoaded();
    expect(claimant.claimUnassignedDraft('station-legacy', 'daily'), isTrue);
    await claimant.flush();
    expect(claimant.isPersistenceHealthy, isTrue);

    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await restored.ensureLoaded();
    expect(
      restored.get('station-legacy', 'daily')?.values['rainfall'],
      6.5,
    );
    expect(restored.listUnassignedDrafts(), isEmpty);
  });

  test('padded active account identifier fails closed instead of being normalized',
      () async {
    final backend = _MemorySecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    store.setActiveAccountKey(' account-a ');
    expect(store.activeAccountKey, isNull);

    await store.ensureLoaded();
    store.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 25},
    );
    await store.flush();

    store.setActiveAccountKey('account-a');
    expect(store.get('station-1', 'hourly'), isNull);
    expect(
      backend.values['metra2027.observation_drafts.v2'],
      isNot(contains('account-a::station-1::hourly')),
    );
  });

  test('padded persisted account identifier is rejected without rewrite',
      () async {
    final backend = _MemorySecureBackend();
    const rawSnapshot = '{"account-a::station-1::hourly":{'
        '"stationId":"station-1","formType":"hourly",'
        '"accountKey":" account-a ","values":{"temperature":22},'
        '"savedAt":"2026-12-06T08:00:00.000Z"}}';
    backend.values['metra2027.observation_drafts.v2'] = rawSnapshot;

    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();
    await store.flush();

    expect(store.isPersistenceHealthy, isFalse);
    expect(store.get('station-1', 'hourly'), isNull);
    expect(
      backend.values['metra2027.observation_drafts.v2'],
      rawSnapshot,
    );
  });

  test('mismatched persisted scope key is quarantined without rewrite',
      () async {
    final backend = _MemorySecureBackend();
    const rawSnapshot = '{"account-b::station-1::hourly":{'
        '"stationId":"station-1","formType":"hourly",'
        '"accountKey":"account-a","values":{"temperature":22},'
        '"savedAt":"2026-12-06T08:00:00.000Z"}}';
    backend.values['metra2027.observation_drafts.v2'] = rawSnapshot;

    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();
    await store.flush();

    expect(store.isPersistenceHealthy, isFalse);
    expect(store.get('station-1', 'hourly'), isNull);
    expect(
      backend.values['metra2027.observation_drafts.v2'],
      rawSnapshot,
    );
  });

  test('stale store cannot delete a newer draft written by another instance',
      () async {
    final backend = _MemorySecureBackend();
    final staleStore = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await staleStore.ensureLoaded();

    staleStore.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 18},
    );
    await staleStore.flush();
    final submittedDraft = staleStore.get('station-1', 'hourly')!;

    final newerWriter = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await newerWriter.ensureLoaded();
    newerWriter.save(
      stationId: 'station-1',
      formType: 'hourly',
      values: const {'temperature': 31},
    );
    await newerWriter.flush();

    // staleStore still holds the submitted snapshot, but the durable record
    // was replaced by another store after its initial read.
    final cleared = await staleStore.clearForAccountAndFlush(
      'station-1',
      'hourly',
      accountKey: 'account-a',
      expectedDraft: submittedDraft,
    );

    expect(cleared, isFalse);
    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await restored.ensureLoaded();
    expect(restored.get('station-1', 'hourly')?.values['temperature'], 31);
  });

  test('late accepted submit cannot clear a newer draft snapshot', () async {
    final backend = _MemorySecureBackend();
    final store = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();

    store.save(
      stationId: 'station-1',
      formType: 'phenomenon',
      values: const {'phenomenonType': 'fog'},
    );
    await store.flush();
    final submittedDraft = store.get('station-1', 'phenomenon')!;

    store.save(
      stationId: 'station-1',
      formType: 'phenomenon',
      values: const {'phenomenonType': 'dust-storm'},
    );
    await store.flush();

    final cleared = await store.clearForAccountAndFlush(
      'station-1',
      'phenomenon',
      accountKey: 'account-a',
      expectedDraft: submittedDraft,
    );

    expect(cleared, isFalse);
    expect(
      store.get('station-1', 'phenomenon')?.values['phenomenonType'],
      'dust-storm',
    );
    final restored = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await restored.ensureLoaded();
    expect(
      restored.get('station-1', 'phenomenon')?.values['phenomenonType'],
      'dust-storm',
    );
  });
}
