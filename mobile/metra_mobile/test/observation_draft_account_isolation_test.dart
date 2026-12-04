import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  MetraLocalSecureStore.useSharedPreferencesForTesting();
  TestWidgetsFlutterBinding.ensureInitialized();

  test('draft queries and cleanup remain isolated across accounts', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ObservationDraftStore.instance;
    await store.ensureLoaded();
    store.clearAll();

    store.setActiveAccountKey('account-a');
    store.save(
      stationId: 'station-a',
      formType: 'hourly',
      values: const {'temperature': 12},
    );

    store.setActiveAccountKey('account-b');
    store.save(
      stationId: 'station-b',
      formType: 'daily',
      values: const {'rainfall': 4},
    );

    store.setActiveAccountKey('account-a');
    expect(store.draftCount, 1);
    expect(store.stationsWithDrafts(), {'station-a'});
    expect(store.formTypesWithDrafts('station-a'), {'hourly'});
    expect(store.draftsForStation('station-b'), isEmpty);

    store.setActiveAccountKey('account-b');
    expect(store.draftCount, 1);
    expect(store.stationsWithDrafts(), {'station-b'});
    expect(store.formTypesWithDrafts('station-b'), {'daily'});
    expect(store.draftsForStation('station-a'), isEmpty);

    store.setActiveAccountKey(null);
    expect(store.draftCount, 0);
    expect(store.stationsWithDrafts(), isEmpty);
    expect(store.draftsForStation('station-a'), isEmpty);

    // Signed-out cleanup must not erase either account's private drafts.
    store.clearStation('station-a');
    store.clearActiveAccountMemory();
    store.setActiveAccountKey('account-a');
    expect(store.hasDraft('station-a', 'hourly'), isTrue);
    store.setActiveAccountKey('account-b');
    expect(store.hasDraft('station-b', 'daily'), isTrue);
  });

  test('unassigned drafts are claimable only by the active account scope', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ObservationDraftStore.instance;
    await store.ensureLoaded();
    store.clearAll();

    store.setActiveAccountKey(null);
    store.save(
      stationId: 'station-legacy',
      formType: 'hourly',
      values: const {'temperature': 9},
    );
    expect(store.listUnassignedDrafts(), isNotEmpty);

    store.setActiveAccountKey('account-a');
    // Active account scope should not list unassigned as its own drafts.
    expect(store.hasDraft('station-legacy', 'hourly'), isFalse);
    expect(store.listUnassignedDrafts(), isNotEmpty);

    final claimed = store.claimUnassignedDraft('station-legacy', 'hourly');
    expect(claimed, isTrue);
    expect(store.hasDraft('station-legacy', 'hourly'), isTrue);
    expect(store.listUnassignedDrafts(), isEmpty);

    store.setActiveAccountKey('account-b');
    expect(store.hasDraft('station-legacy', 'hourly'), isFalse);
    // The draft has already left quarantine and belongs to account A.
    // Account B must not be able to claim it again or change its owner.
    expect(
      store.claimUnassignedDraft('station-legacy', 'hourly'),
      isFalse,
    );
    expect(store.listUnassignedDrafts(), isEmpty);

    store.setActiveAccountKey('account-a');
    expect(store.get('station-legacy', 'hourly')?.values['temperature'], 9);
    await store.flush();
    final reloaded = ObservationDraftStore.forTesting();
    reloaded.setActiveAccountKey('account-b');
    await reloaded.ensureLoaded();
    expect(reloaded.hasDraft('station-legacy', 'hourly'), isFalse);
    reloaded.setActiveAccountKey('account-a');
    expect(reloaded.get('station-legacy', 'hourly')?.values['temperature'], 9);
  });

  test('account drafts remain isolated after secure snapshot reload', () async {
    SharedPreferences.setMockInitialValues({});
    final firstProcess = ObservationDraftStore.forTesting();
    await firstProcess.ensureLoaded();

    firstProcess.setActiveAccountKey('account-a');
    firstProcess.save(
      stationId: 'station-shared',
      formType: 'hourly',
      values: const {'temperature': 17},
    );
    await firstProcess.flush();

    firstProcess.setActiveAccountKey('account-b');
    firstProcess.save(
      stationId: 'station-shared',
      formType: 'hourly',
      values: const {'temperature': 29},
    );
    await firstProcess.flush();

    // Recreate the store to model a fresh application process loading the
    // persisted protected snapshot rather than relying on in-memory filtering.
    final afterRestart = ObservationDraftStore.forTesting();
    afterRestart.setActiveAccountKey('account-a');
    await afterRestart.ensureLoaded();
    expect(
      afterRestart.get('station-shared', 'hourly')?.values['temperature'],
      17,
    );
    expect(afterRestart.draftCount, 1);

    afterRestart.setActiveAccountKey('account-b');
    expect(
      afterRestart.get('station-shared', 'hourly')?.values['temperature'],
      29,
    );
    expect(afterRestart.draftCount, 1);

    afterRestart.setActiveAccountKey(null);
    expect(afterRestart.draftCount, 0);
    expect(afterRestart.get('station-shared', 'hourly'), isNull);
  });

  test('empty save removes a persisted draft written by another store instance', () async {
    SharedPreferences.setMockInitialValues({});
    // Load the second store before the writer creates the persisted row.
    final staleStore = ObservationDraftStore.forTesting();
    staleStore.setActiveAccountKey('account-a');
    await staleStore.ensureLoaded();
    expect(staleStore.hasDraft('station-race', 'hourly'), isFalse);

    final writer = ObservationDraftStore.forTesting();
    await writer.ensureLoaded();
    writer.setActiveAccountKey('account-a');
    writer.save(
      stationId: 'station-race',
      formType: 'hourly',
      values: const {'temperature': 18},
    );
    await writer.flush();

    // Empty save is a scoped clear. It must still reconcile the persisted
    // snapshot even though no in-memory entry was removed.
    staleStore.save(
      stationId: 'station-race',
      formType: 'hourly',
      values: const {},
    );
    await staleStore.flush();

    final reloaded = ObservationDraftStore.forTesting();
    reloaded.setActiveAccountKey('account-a');
    await reloaded.ensureLoaded();
    expect(reloaded.hasDraft('station-race', 'hourly'), isFalse);
  });

  test('account clear removes a draft written after this store loaded', () async {
    SharedPreferences.setMockInitialValues({});
    final staleStore = ObservationDraftStore.forTesting();
    staleStore.setActiveAccountKey('account-a');
    await staleStore.ensureLoaded();
    expect(staleStore.hasDraft('station-clear-race', 'hourly'), isFalse);

    final writer = ObservationDraftStore.forTesting();
    writer.setActiveAccountKey('account-a');
    await writer.ensureLoaded();
    writer.save(
      stationId: 'station-clear-race',
      formType: 'hourly',
      values: const {'temperature': 21},
    );
    await writer.flush();

    staleStore.clearForAccount(
      'station-clear-race',
      'hourly',
      accountKey: 'account-a',
    );
    await staleStore.flush();

    final reloaded = ObservationDraftStore.forTesting();
    reloaded.setActiveAccountKey('account-a');
    await reloaded.ensureLoaded();
    expect(reloaded.hasDraft('station-clear-race', 'hourly'), isFalse);
  });

}
