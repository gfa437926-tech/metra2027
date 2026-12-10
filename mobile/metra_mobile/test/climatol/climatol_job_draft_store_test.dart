import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/features/climatol/climatol_job_draft.dart';
import 'package:metra_mobile/features/climatol/climatol_job_draft_store.dart';

class _MemorySecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {};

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

void main() {
  late _MemorySecureBackend backend;
  late ClimatolJobDraftStore store;

  setUp(() {
    backend = _MemorySecureBackend();
    store = ClimatolJobDraftStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
  });

  test('securely saves and restores a draft for the same account and station',
      () async {
    final draft = ClimatolJobDraft(
      stationId: 'station-01',
      variableCodes: {'TX', 'TN'},
      frequency: ClimatolFrequency.monthly,
      startYear: 1990,
      endYear: 2020,
      referenceStationIds: ['station-02'],
      notes: 'Review metadata',
    );

    await store.save(
      accountKey: 'user-a',
      stationId: 'station-01',
      draft: draft,
    );

    final restored = await store.load(
      accountKey: 'user-a',
      stationId: 'station-01',
    );

    expect(restored?.toJson(), draft.toJson());
    expect(backend.values, hasLength(1));
  });

  test('account and station scopes cannot read another saved draft', () async {
    await store.save(
      accountKey: 'user-a',
      stationId: 'station-01',
      draft: const ClimatolJobDraft(stationId: 'station-01', notes: 'private'),
    );

    expect(
      await store.load(accountKey: 'user-b', stationId: 'station-01'),
      isNull,
    );
    expect(
      await store.load(accountKey: 'user-a', stationId: 'station-02'),
      isNull,
    );
  });

  test('clears only the selected account and station draft', () async {
    await store.save(
      accountKey: 'user-a',
      stationId: 'station-01',
      draft: const ClimatolJobDraft(stationId: 'station-01', notes: 'remove'),
    );
    await store.save(
      accountKey: 'user-a',
      stationId: 'station-02',
      draft: const ClimatolJobDraft(stationId: 'station-02', notes: 'keep'),
    );
    await store.save(
      accountKey: 'user-b',
      stationId: 'station-01',
      draft: const ClimatolJobDraft(stationId: 'station-01', notes: 'keep'),
    );

    await store.clear(accountKey: 'user-a', stationId: 'station-01');

    expect(
      await store.load(accountKey: 'user-a', stationId: 'station-01'),
      isNull,
    );
    expect(
      (await store.load(accountKey: 'user-a', stationId: 'station-02'))?.notes,
      'keep',
    );
    expect(
      (await store.load(accountKey: 'user-b', stationId: 'station-01'))?.notes,
      'keep',
    );
    expect(backend.values, hasLength(2));
  });

  test('rejects malformed or mismatched stored envelopes', () async {
    final encodedScope =
        base64Url.encode(utf8.encode('user-a\u0000station-01'));
    await backend.write(
      'metra2027.climatol.draft.v1.$encodedScope',
      '{"schemaVersion":1,"kind":"wrong","accountKey":"user-a",'
          '"stationId":"station-01","draft":{}}',
    );

    await expectLater(
      store.load(accountKey: 'user-a', stationId: 'station-01'),
      throwsFormatException,
    );
  });

  test('strict parser rejects executed or unsupported snapshots', () {
    final json = const ClimatolJobDraft(stationId: 'station-01').toJson();
    expect(ClimatolJobDraft.tryParse(json), isNotNull);
    expect(
      ClimatolJobDraft.tryParse({...json, 'executionStatus': 'completed'}),
      isNull,
    );
    expect(
      ClimatolJobDraft.tryParse({
        ...json,
        'variableCodes': ['TX', 'UNAPPROVED_CODE'],
      }),
      isNull,
    );
    expect(
      const ClimatolJobDraft(
        stationId: 'station-01',
        variableCodes: {'UNAPPROVED_CODE'},
        startYear: 2000,
        endYear: 2020,
      ).isStructurallyReady,
      isFalse,
    );
    expect(
      ClimatolJobDraft.tryParse({...json, 'schemaVersion': 2}),
      isNull,
    );
    expect(
      ClimatolJobDraft.tryParse({...json, 'stationId': ' station-01'}),
      isNull,
    );
    expect(
      ClimatolJobDraft.tryParse({
        ...json,
        'referenceStationIds': ['station-01'],
      }),
      isNull,
    );
    expect(
      const ClimatolJobDraft(
        stationId: 'station-01',
        variableCodes: {'TX'},
        startYear: 2000,
        endYear: 2020,
        referenceStationIds: ['station-01'],
      ).isStructurallyReady,
      isFalse,
    );
    expect(
      ClimatolJobDraft.tryParse({
        ...json,
        'startYear': 1799,
        'endYear': 2020,
      }),
      isNull,
    );
    expect(
      ClimatolJobDraft.tryParse({
        ...json,
        'startYear': 2021,
        'endYear': 2020,
      }),
      isNull,
    );
    expect(
      ClimatolJobDraft.tryParse({
        ...json,
        'startYear': 1800,
        'endYear': 2201,
      }),
      isNull,
    );
  });

  test('readiness rejects out-of-range start and end years', () {
    const invalidStart = ClimatolJobDraft(
      stationId: 'station-01',
      variableCodes: {'TX'},
      startYear: 2201,
      endYear: 2201,
    );
    const invalidEnd = ClimatolJobDraft(
      stationId: 'station-01',
      variableCodes: {'TX'},
      startYear: 1799,
      endYear: 1799,
    );

    expect(invalidStart.hasValidYears, isFalse);
    expect(invalidStart.isStructurallyReady, isFalse);
    expect(invalidEnd.hasValidYears, isFalse);
    expect(invalidEnd.isStructurallyReady, isFalse);
  });

  test('rejects empty or whitespace-padded storage scope identifiers', () async {
    await expectLater(
      store.load(accountKey: '', stationId: 'station-01'),
      throwsArgumentError,
    );
    await expectLater(
      store.load(accountKey: 'user-a', stationId: ' station-01'),
      throwsArgumentError,
    );
    await expectLater(
      store.clear(accountKey: 'user-a ', stationId: 'station-01'),
      throwsArgumentError,
    );
  });

  test('does not persist a draft under a different station scope', () async {
    const draft = ClimatolJobDraft(stationId: 'station-02', notes: 'private');

    await expectLater(
      store.save(
        accountKey: 'user-a',
        stationId: 'station-01',
        draft: draft,
      ),
      throwsArgumentError,
    );
    expect(backend.values, isEmpty);
  });

  test('rejects syntactically malformed secure payloads', () async {
    final encodedScope =
        base64Url.encode(utf8.encode('user-a\u0000station-01'));
    await backend.write(
      'metra2027.climatol.draft.v1.$encodedScope',
      '{not-json',
    );

    await expectLater(
      store.load(accountKey: 'user-a', stationId: 'station-01'),
      throwsFormatException,
    );
  });
}
