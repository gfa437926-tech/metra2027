import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/observations/observation_submit_flow.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';

class _FailOnDraftDeletionWriteSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {};
  int writeAttempts = 0;
  int successfulWrites = 0;
  bool rejectedDeletionWrite = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writeAttempts++;
    // Save and explicit pre-network flush are the first two writes. Reject
    // the third transaction: deletion after the server has accepted submit.
    if (writeAttempts == 3) {
      rejectedDeletionWrite = true;
      throw StateError('simulated durable draft deletion failure');
    }
    values[key] = value;
    successfulWrites++;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FailOnSecondWriteSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = {};
  int writes = 0;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writes++;
    if (writes == 2) {
      throw StateError('simulated identity retirement failure');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FailingSecureBackend implements MetraLocalSecureBackend {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {
    throw StateError('secure storage unavailable');
  }

  @override
  Future<void> delete(String key) async {}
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  MetraLocalSecureStore.useSharedPreferencesForTesting();

  const stationId = '11111111-1111-4111-8111-111111111111';

  setUp(() {
    ObservationDraftStore.instance.setActiveAccountKey('test-account');
    ObservationDraftStore.instance.clearAll();
    ObservationSubmissionIdentityStore.instance.resetForTesting();
  });

  MetraApiClient clientWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'token',
    client: MockClient(handler),
    requestTimeout: const Duration(seconds: 5),
  );

  test('identity singleton reset rebinds the current protected store', () async {
    final identities = ObservationSubmissionIdentityStore.instance;
    final firstBackend = _MemorySecureBackend();
    identities.resetForTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: firstBackend),
    );

    final first = await identities.getOrCreate(
      accountScope: 'identity-reset-test-account',
      fingerprint: 'stable-observation-payload',
      formType: 'hourly',
      stationId: stationId,
    );

    final secondBackend = _MemorySecureBackend();
    identities.resetForTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: secondBackend),
    );
    final second = await identities.getOrCreate(
      accountScope: 'identity-reset-test-account',
      fingerprint: 'stable-observation-payload',
      formType: 'daily',
      stationId: '22222222-2222-4222-8222-222222222222',
    );

    expect(second.idempotencyKey, isNot(first.idempotencyKey));
    expect(firstBackend.values, contains('metra2027.observation_submission_identities.v1'));
    expect(secondBackend.values, contains('metra2027.observation_submission_identities.v1'));
  });

  test('identity stores sharing one secure backend serialize snapshot updates', () async {
    final backend = _MemorySecureBackend();
    final firstStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    final secondStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );

    final identities = await Future.wait([
      firstStore.getOrCreate(
        accountScope: 'account-a',
        fingerprint: 'payload-a',
        formType: 'hourly',
        stationId: stationId,
      ),
      secondStore.getOrCreate(
        accountScope: 'account-b',
        fingerprint: 'payload-b',
        formType: 'daily',
        stationId: '22222222-2222-4222-8222-222222222222',
      ),
    ]);

    expect(identities, hasLength(2));
    final snapshot = jsonDecode(
      backend.values['metra2027.observation_submission_identities.v1']!,
    ) as Map<String, dynamic>;
    expect(snapshot, hasLength(2));
    expect(
      snapshot.keys.any((key) => key.contains('account-a')),
      isTrue,
    );
    expect(
      snapshot.keys.any((key) => key.contains('account-b')),
      isTrue,
    );
  });

  test('missing active account fails closed before draft or network', () async {
    var networkCalls = 0;
    final api = clientWith((request) async {
      networkCalls++;
      return http.Response(
        jsonEncode({'isValid': true, 'issues': <Object>[]}),
        200,
      );
    });
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    await drafts.ensureLoaded();
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 19},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('الحساب النشط'));
    expect(networkCalls, 0);
    expect(drafts.draftCount, 0);
    api.close();
  });

  test('successful validate+submit clears draft and returns success', () async {
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: {'temp': 20},
    );
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        return http.Response(
          jsonEncode({'id': 'obs-1', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);
    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 20},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(outcome.succeeded, isTrue);
    expect(outcome.clearedDraft, isTrue);
    expect(
      ObservationDraftStore.instance.hasDraft(stationId, 'hourly'),
      isFalse,
    );
    api.close();
  });

  test('invalid validation keeps draft and returns failure', () async {
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'daily',
      values: {'x': 1},
    );
    final api = clientWith((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'isValid': false,
            'issues': [
              {'field': 'x', 'message': 'حقل ناقص'},
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final flow = ObservationSubmitFlow(api: api);
    final outcome = await flow.validateAndSubmit(
      formType: 'daily',
      stationId: stationId,
      values: {'x': 1},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(outcome.succeeded, isFalse);
    expect(outcome.fieldErrors['x'], 'حقل ناقص');
    expect(
      ObservationDraftStore.instance.hasDraft(stationId, 'daily'),
      isTrue,
    );
    api.close();
  });

  test('auth failure maps to Arabic message without clearing draft', () async {
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: {'temp': 12},
    );
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      return http.Response('unauthorized', 401);
    });
    final flow = ObservationSubmitFlow(api: api);
    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 12},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('الجلسة'));
    expect(
      ObservationDraftStore.instance.hasDraft(stationId, 'hourly'),
      isTrue,
    );
    api.close();
  });

  test('idempotency key reused for identical payload retry', () async {
    String? firstKey;
    String? secondKey;
    var submitCalls = 0;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        submitCalls += 1;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final key = body['idempotency_key']?.toString() ??
            body['idempotencyKey']?.toString();
        if (submitCalls == 1) {
          firstKey = key;
          return http.Response('gateway timeout', 504);
        }
        secondKey = key;
        return http.Response(
          jsonEncode({'id': 'obs-2', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);
    final values = {'temp': 21};
    final first = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: values,
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(first.succeeded, isFalse);
    final second = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: values,
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(second.succeeded, isTrue);
    expect(firstKey, isNotNull);
    expect(secondKey, firstKey);
    api.close();
  });

  test('equivalent payload maps keep identity regardless of key order', () async {
    final keys = <String>[];
    var submitCalls = 0;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        submitCalls++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        keys.add(body['idempotencyKey'].toString());
        return submitCalls == 1
            ? http.Response('gateway timeout', 504)
            : http.Response(
                jsonEncode({'id': 'obs-canonical', 'status': 'submitted'}),
                200,
              );
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);
    Future<void> attempt(Map<String, Object?> values) async {
      await flow.validateAndSubmit(
        formType: 'hourly',
        stationId: stationId,
        values: values,
        successMessageAr: 'تم',
        validationFallbackAr: 'فشل',
      );
    }

    await attempt({'temp': 21, 'humidity': 60});
    await attempt({'humidity': 60, 'temp': 21});
    expect(keys, hasLength(2));
    expect(keys[0], keys[1]);
    api.close();
  });

  test('idempotency key is not reused across station or form scope', () async {
    final keys = <String>[];
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        keys.add(
          body['idempotency_key']?.toString() ??
              body['idempotencyKey']?.toString() ??
              '',
        );
        return http.Response('gateway timeout', 504);
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);
    Future<void> attempt(String type, String station) async {
      await flow.validateAndSubmit(
        formType: type,
        stationId: station,
        values: const {'temp': 21},
        successMessageAr: 'تم',
        validationFallbackAr: 'فشل',
      );
    }

    await attempt('hourly', stationId);
    await attempt('daily', stationId);
    await attempt('hourly', '22222222-2222-4222-8222-222222222222');
    expect(keys, hasLength(3));
    expect(keys.toSet(), hasLength(3));
    api.close();
  });

  test('retains values as draft before network on validation failure', () async {
    final api = clientWith((request) async {
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'isValid': false,
            'issues': [
              {'field': 'temp', 'message': 'خارج النطاق'},
            ],
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final flow = ObservationSubmitFlow(api: api);
    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 99},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(outcome.succeeded, isFalse);
    expect(outcome.fieldErrors['temp'], 'خارج النطاق');
    final draft = ObservationDraftStore.instance.get(stationId, 'hourly');
    expect(draft, isNotNull);
    expect(draft!.values['temp'], 99);
    api.close();
  });

  test('interleaved retries retain each payload idempotency key', () async {
    final keysByPayload = <String, List<String>>{};
    final attemptsByPayload = <String, int>{};
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final value = (body['payload'] as Map<String, dynamic>)['temp'].toString();
        final key = (body['idempotency_key'] ?? body['idempotencyKey']).toString();
        keysByPayload.putIfAbsent(value, () => []).add(key);
        final attempt = (attemptsByPayload[value] ?? 0) + 1;
        attemptsByPayload[value] = attempt;
        if (value == '21' && attempt == 1) {
          return http.Response('gateway timeout', 504);
        }
        if (value == '22' && attempt == 1) {
          return http.Response('gateway timeout', 504);
        }
        return http.Response(
          jsonEncode({'id': 'obs-$value', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);

    Future<void> attempt(int temperature) async {
      await flow.validateAndSubmit(
        formType: 'hourly',
        stationId: stationId,
        values: {'temp': temperature},
        successMessageAr: 'تم',
        validationFallbackAr: 'فشل',
      );
    }

    await attempt(21); // first payload fails
    await attempt(22); // second payload fails and must not replace first key
    await attempt(21); // retry first payload
    await attempt(22); // retry second payload

    expect(keysByPayload['21'], hasLength(2));
    expect(keysByPayload['21']![0], keysByPayload['21']![1]);
    expect(keysByPayload['22'], hasLength(2));
    expect(keysByPayload['22']![0], keysByPayload['22']![1]);
    expect(keysByPayload['21']![0], isNot(keysByPayload['22']![0]));
    api.close();
  });

  test('durable idempotency identity survives store recreation', () async {
    const fingerprint = '{"formType":"hourly","stationId":"$stationId","values":{"temp":17}}';
    const accountScope = 'account-1';
    final firstStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final first = await firstStore.getOrCreate(
      accountScope: accountScope,
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );

    // A new store instance models a fresh flow after application restart.
    final recreatedStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final afterRestart = await recreatedStore.getOrCreate(
      accountScope: accountScope,
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(afterRestart.idempotencyKey, first.idempotencyKey);
    expect(afterRestart.observedAt, first.observedAt);

    await recreatedStore.remove(
      accountScope: accountScope,
      fingerprint: fingerprint,
    );
    final nextStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final afterConfirmedSuccess = await nextStore.getOrCreate(
      accountScope: accountScope,
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(afterConfirmedSuccess.idempotencyKey, isNot(first.idempotencyKey));
  });

  test('durable retry identities remain isolated across accounts', () async {
    const fingerprint = '{"formType":"hourly","stationId":"$stationId","values":{"temp":18}}';
    final firstStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final accountA = await firstStore.getOrCreate(
      accountScope: 'account-a',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    final accountB = await firstStore.getOrCreate(
      accountScope: 'account-b',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(accountA.idempotencyKey, isNot(accountB.idempotencyKey));

    final afterRestart = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final restoredA = await afterRestart.getOrCreate(
      accountScope: 'account-a',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    final restoredB = await afterRestart.getOrCreate(
      accountScope: 'account-b',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(restoredA.idempotencyKey, accountA.idempotencyKey);
    expect(restoredB.idempotencyKey, accountB.idempotencyKey);
    expect(restoredA.idempotencyKey, isNot(restoredB.idempotencyKey));
  });

  test('account switch during validation aborts before submission', () async {
    final validationStarted = Completer<void>();
    final validationGate = Completer<http.Response>();
    var submitCalls = 0;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        if (!validationStarted.isCompleted) validationStarted.complete();
        return validationGate.future;
      }
      if (request.url.path.contains('/observations')) {
        submitCalls++;
        return http.Response(
          jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 25},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    await validationStarted.future;
    drafts.setActiveAccountKey('account-B');
    validationGate.complete(http.Response(
      jsonEncode({'isValid': true, 'issues': <Object>[]}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(submitCalls, 0);
    drafts.setActiveAccountKey('account-A');
    expect(drafts.hasDraft(stationId, 'hourly'), isTrue);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.hasDraft(stationId, 'hourly'), isFalse);
    api.close();
  });

  test('account switch during submit preserves both drafts and original retry identity', () async {
    final submitStarted = Completer<void>();
    final submitGate = Completer<http.Response>();
    var tokenProviderCalls = 0;
    String? submitAuthorization;
    String? submittedIdempotencyKey;
    final identityStore = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async {
        tokenProviderCalls++;
        return tokenProviderCalls == 1 ? 'token-account-A' : 'token-account-B';
      },
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.contains('/observations')) {
          submitAuthorization = request.headers['Authorization'];
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          submittedIdempotencyKey =
              (body['idempotency_key'] ?? body['idempotencyKey']).toString();
          if (!submitStarted.isCompleted) submitStarted.complete();
          return submitGate.future;
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identityStore,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 27},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    await submitStarted.future;
    drafts.setActiveAccountKey('account-B');
    drafts.save(
      stationId: stationId,
      formType: 'hourly',
      values: {'temp': 31},
    );
    await drafts.flush();
    submitGate.complete(http.Response(
      jsonEncode({'id': 'obs-accepted', 'status': 'submitted'}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(submitAuthorization, 'Bearer token-account-A');
    expect(tokenProviderCalls, 1);
    expect(submittedIdempotencyKey, isNotEmpty);
    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationId,
      'values': {'temp': 27},
    });
    final restoredIdentity = await identityStore.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(restoredIdentity.idempotencyKey, submittedIdempotencyKey);
    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationId, 'hourly')!.values['temp'], 27);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationId, 'hourly')!.values['temp'], 31);
    api.close();
  });

  test('station context change during validation aborts before submission', () async {
    final validationStarted = Completer<void>();
    final validationGate = Completer<http.Response>();
    var submitCalls = 0;
    var stationContextCurrent = true;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        if (!validationStarted.isCompleted) validationStarted.complete();
        return validationGate.future;
      }
      if (request.url.path.contains('/observations')) {
        submitCalls++;
        return http.Response(
          jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('test-account');
    await drafts.ensureLoaded();
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 26},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );
    await validationStarted.future;
    stationContextCurrent = false;
    validationGate.complete(http.Response(
      jsonEncode({'isValid': true, 'issues': <Object>[]}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(submitCalls, 0);
    expect(drafts.hasDraft(stationId, 'hourly'), isTrue);
    api.close();
  });

  test('does not submit when durable retry identity cannot be stored', () async {
    var validationCalls = 0;
    var submitCalls = 0;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        validationCalls++;
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        submitCalls++;
        return http.Response(
          jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('test-account');
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(
        backend: _FailingSecureBackend(),
      ),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 18},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    expect(outcome.succeeded, isFalse);
    expect(validationCalls, 1);
    expect(submitCalls, 0);
    expect(drafts.hasDraft(stationId, 'hourly'), isTrue);
    api.close();
  });

  test('does not send observation when secure draft persistence fails', () async {
    var requests = 0;
    final api = clientWith((request) async {
      requests++;
      return http.Response(
        jsonEncode({'isValid': true, 'issues': <Object>[]}),
        200,
      );
    });
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(
        backend: _FailingSecureBackend(),
      ),
    )..setActiveAccountKey('test-account');
    final flow = ObservationSubmitFlow(api: api, draftStore: drafts);
    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 19},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('لم يتم إرسال الرصد'));
    expect(requests, 0);
    expect(drafts.hasDraft(stationId, 'hourly'), isTrue);
    expect(drafts.isPersistenceHealthy, isFalse);
    api.close();
  });

  test('401 on submit keeps draft and reports session message', () async {
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.contains('/observations')) {
        return http.Response('unauthorized', 401);
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);
    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 18},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('الجلسة'));
    final draft = ObservationDraftStore.instance.get(stationId, 'hourly');
    expect(draft, isNotNull);
    expect(draft!.values['temp'], 18);
    api.close();
  });

  test('identity store reset isolates untrusted state across tests', () async {
    final polluted = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(
        backend: _FailingSecureBackend(),
      ),
    );
    try {
      await polluted.getOrCreate(
        accountScope: 'acc',
        fingerprint: 'fp',
        formType: 'hourly',
        stationId: stationId,
      );
    } catch (_) {}
    ObservationSubmissionIdentityStore.instance.resetForTesting();
    final clean = ObservationSubmissionIdentityStore.instance;
    final identity = await clean.getOrCreate(
      accountScope: 'test-account',
      fingerprint: 'fp-clean',
      formType: 'hourly',
      stationId: stationId,
    );
    expect(identity.idempotencyKey, isNotEmpty);
  });

  test(
    'accepted submit retains draft when durable identity retirement fails',
    () async {
    final backend = _FailOnSecondWriteSecureBackend();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    var submitCalls = 0;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        submitCalls++;
        return http.Response(
          jsonEncode({'id': 'obs-accepted', 'status': 'submitted'}),
          200,
        );
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api, identityStore: identities);

    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: {'temp': 23},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    expect(submitCalls, 1);
    expect(outcome.succeeded, isTrue);
    expect(outcome.clearedDraft, isFalse);
    expect(
      ObservationDraftStore.instance.hasDraft(stationId, 'hourly'),
      isTrue,
    );
    expect(backend.writes, 2);
    api.close();
  });

  test('account switch while resolving token aborts before validation', () async {
    SharedPreferences.setMockInitialValues({});
    final token = Completer<String?>();
    final tokenRequested = Completer<void>();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-a');
    await drafts.ensureLoaded();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    var requests = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () {
        if (!tokenRequested.isCompleted) tokenRequested.complete();
        return token.future;
      },
      client: MockClient((_) async {
        requests++;
        return http.Response(jsonEncode({'isValid': true, 'issues': []}), 200);
      }),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 27},
      successMessageAr: 'تم',
      validationFallbackAr: 'تعذر التحقق',
    );
    await tokenRequested.future;
    drafts.setActiveAccountKey('account-b');
    token.complete('account-a-token');

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(requests, 0);
    expect(drafts.activeAccountKey, 'account-b');
    drafts.setActiveAccountKey('account-a');
    expect(drafts.get(stationId, 'hourly')?.values['temp'], 27);
    api.close();
  });

  test(
    'station context switch during pending submit preserves retry identity',
    () async {
    final submitStarted = Completer<void>();
    final submitGate = Completer<http.Response>();
    var stationContextCurrent = true;
    String? submittedIdempotencyKey;
    final secureStore = MetraLocalSecureStore.forTesting();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: secureStore,
    );
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        submittedIdempotencyKey =
            (body['idempotency_key'] ?? body['idempotencyKey']).toString();
        if (!submitStarted.isCompleted) submitStarted.complete();
        return submitGate.future;
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api, identityStore: identities);
    const values = <String, Object?>{'temp': 24};

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: values,
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );
    await submitStarted.future;
    stationContextCurrent = false;
    submitGate.complete(http.Response(
      jsonEncode({'id': 'obs-station-switch', 'status': 'submitted'}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(
      ObservationDraftStore.instance.hasDraft(stationId, 'hourly'),
      isTrue,
    );

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationId,
      'values': {'temp': 24},
    });
    final retry = await identities.getOrCreate(
      accountScope: 'test-account',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(submittedIdempotencyKey, isNotEmpty);
    expect(retry.idempotencyKey, submittedIdempotencyKey);
    api.close();
  });
  test('station switch during submit preserves both station drafts and original retry identity', () async {
    const nextStationId = '22222222-2222-4222-8222-222222222222';
    final submitStarted = Completer<void>();
    final submitGate = Completer<http.Response>();
    var stationContextCurrent = true;
    String? submittedIdempotencyKey;
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('test-account');
    await drafts.ensureLoaded();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        submittedIdempotencyKey =
            (body['idempotency_key'] ?? body['idempotencyKey']).toString();
        if (!submitStarted.isCompleted) submitStarted.complete();
        return submitGate.future;
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 26},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );
    await submitStarted.future;
    stationContextCurrent = false; // The user selected another station.
    drafts.save(
      stationId: nextStationId,
      formType: 'hourly',
      values: const {'temp': 18},
    );
    await drafts.flush();
    submitGate.complete(http.Response(
      jsonEncode({'id': 'accepted-before-switch', 'status': 'submitted'}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submittedIdempotencyKey, isNotEmpty);
    expect(drafts.get(stationId, 'hourly')?.values['temp'], 26);
    expect(drafts.get(nextStationId, 'hourly')?.values['temp'], 18);

    final originalFingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationId,
      'values': {'temp': 26},
    });
    final retry = await identities.getOrCreate(
      accountScope: 'test-account',
      fingerprint: originalFingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(retry.idempotencyKey, submittedIdempotencyKey);
    api.close();
  });

  test('newer draft edits made during submit are never cleared', () async {
    SharedPreferences.setMockInitialValues({});
    final submitStarted = Completer<void>();
    final submitResponse = Completer<http.Response>();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('test-account');
    await drafts.ensureLoaded();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    String? submittedKey;
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        submittedKey =
            (body['idempotency_key'] ?? body['idempotencyKey']).toString();
        if (!submitStarted.isCompleted) submitStarted.complete();
        return submitResponse.future;
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 29},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    await submitStarted.future;
    drafts.save(
      stationId: stationId,
      formType: 'hourly',
      values: const {'temp': 30},
    );
    await drafts.flush();
    submitResponse.complete(
      http.Response(
        jsonEncode({'id': 'accepted-original', 'status': 'submitted'}),
        200,
      ),
    );

    final outcome = await pending;
    expect(outcome.succeeded, isTrue);
    expect(outcome.clearedDraft, isFalse);
    expect(drafts.get(stationId, 'hourly')?.values['temp'], 30);
    final originalFingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationId,
      'values': {'temp': 29},
    });
    final retry = await identities.getOrCreate(
      accountScope: 'test-account',
      fingerprint: originalFingerprint,
      formType: 'hourly',
      stationId: stationId,
    );
    expect(retry.idempotencyKey, submittedKey);
    api.close();
  });

  test('client timeout keeps the original idempotency key for retry', () async {
    SharedPreferences.setMockInitialValues({});
    final firstSubmitResponse = Completer<http.Response>();
    final firstSubmitStarted = Completer<void>();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('test-account');
    await drafts.ensureLoaded();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final submitKeys = <String>[];
    var submitCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      requestTimeout: const Duration(milliseconds: 20),
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.contains('/observations')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          submitKeys.add(
            (body['idempotency_key'] ?? body['idempotencyKey']).toString(),
          );
          submitCalls++;
          if (submitCalls == 1) {
            firstSubmitStarted.complete();
            return firstSubmitResponse.future;
          }
          return http.Response(
            jsonEncode({'id': 'accepted-on-retry', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final first = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    await firstSubmitStarted.future;
    final firstOutcome = await first;
    expect(firstOutcome.succeeded, isFalse);
    expect(firstOutcome.messageAr, contains('لا يمكن الجزم'));
    expect(drafts.get(stationId, 'hourly')?.values['temp'], 28);
    // Simulate the server completing after the client has timed out.
    firstSubmitResponse.complete(
      http.Response(
        jsonEncode({'id': 'accepted-after-timeout', 'status': 'submitted'}),
        200,
      ),
    );

    final retryOutcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    expect(retryOutcome.succeeded, isTrue);
    expect(retryOutcome.clearedDraft, isTrue);
    expect(submitKeys, hasLength(2));
    expect(submitKeys[1], submitKeys[0]);
    api.close();
  });

  test('concurrent identical submits share one in-flight submission and durable key', () async {
    final submitKeys = <String>[];
    var submitCalls = 0;
    final submitStarted = Completer<void>();
    final submitResponse = Completer<http.Response>();
    final api = clientWith((request) async {
      if (request.url.path.contains('/validate')) {
        return http.Response(
          jsonEncode({'isValid': true, 'issues': <Object>[]}),
          200,
        );
      }
      if (request.url.path.contains('/observations')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        submitKeys.add(
          (body['idempotency_key'] ?? body['idempotencyKey']).toString(),
        );
        submitCalls++;
        if (!submitStarted.isCompleted) submitStarted.complete();
        return submitResponse.future;
      }
      return http.Response('not found', 404);
    });
    final flow = ObservationSubmitFlow(api: api);

    final first = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    // Wait until the first request is already in flight before invoking the
    // identical operation again. This verifies true overlap, not scheduling.
    await submitStarted.future;
    final second = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationId,
      values: const {'temp': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    expect(submitCalls, 1);
    submitResponse.complete(
      http.Response(
        jsonEncode({'id': 'obs-concurrent', 'status': 'submitted'}),
        200,
      ),
    );
    final outcomes = await Future.wait([first, second]);

    expect(outcomes.every((outcome) => outcome.succeeded), isTrue);
    expect(submitCalls, 1);
    expect(submitKeys, hasLength(1));
    expect(submitKeys.single, isNotEmpty);
    expect(identical(outcomes.first, outcomes.last), isTrue);
    api.close();
  });

  test(
    'accepted submit keeps retry identity when draft deletion is not durable',
    () async {
      final draftBackend = _FailOnDraftDeletionWriteSecureBackend();
      final drafts = ObservationDraftStore.forTesting(
        secureStore: MetraLocalSecureStore.forTesting(backend: draftBackend),
      )..setActiveAccountKey('test-account');
      await drafts.ensureLoaded();
      final identities = ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      );
      String? submittedKey;
      final api = clientWith((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.contains('/observations')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          submittedKey =
              (body['idempotency_key'] ?? body['idempotencyKey']).toString();
          return http.Response(
            jsonEncode({'id': 'obs-draft-clear-failed', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      try {
        final flow = ObservationSubmitFlow(
          api: api,
          draftStore: drafts,
          identityStore: identities,
        );

        final outcome = await flow.validateAndSubmit(
          formType: 'hourly',
          stationId: stationId,
          values: const {'temp': 29},
          successMessageAr: 'تم',
          validationFallbackAr: 'فشل',
        );

        expect(outcome.succeeded, isTrue, reason: outcome.messageAr);
        expect(outcome.clearedDraft, isFalse);
        expect(drafts.get(stationId, 'hourly')?.values['temp'], 29);
        expect(draftBackend.successfulWrites, 2);
        expect(draftBackend.writeAttempts, 3,
            reason: 'the third write must be the rejected post-submit deletion');
        expect(draftBackend.rejectedDeletionWrite, isTrue);
        expect(submittedKey, isNotEmpty);
        final fingerprint = jsonEncode({
          'formType': 'hourly',
          'stationId': stationId,
          'values': {'temp': 29},
        });
        final retry = await identities.getOrCreate(
          accountScope: 'test-account',
          fingerprint: fingerprint,
          formType: 'hourly',
          stationId: stationId,
        );
        expect(retry.idempotencyKey, submittedKey);
      } finally {
        api.close();
      }
    },
  );

}
