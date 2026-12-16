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


class _GateDraftSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};
  final writeStarted = Completer<void>();
  final writeGate = Completer<void>();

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
  SharedPreferences.setMockInitialValues({});
  MetraLocalSecureStore.useSharedPreferencesForTesting();

  const stationA = '11111111-1111-4111-8111-111111111111';
  const stationB = '22222222-2222-4222-8222-222222222222';

  // Each test owns an isolated store. Clear legacy plaintext keys before
  // loading injected secure backends so migration cannot block a gated write
  // before the test has a chance to release its gate.
  setUp(() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('metra2027.observation_drafts.v2');
    await preferences.remove('metra2027.observation_drafts.v1');
  });

  test('station switch while submit is pending preserves original draft and retry identity', () async {
    final submitStarted = Completer<void>();
    final submitGate = Completer<http.Response>();
    var stationContextCurrent = true;
    var submitCalls = 0;
    String? submittedKey;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          submittedKey = (body['idempotency_key'] ?? body['idempotencyKey']).toString();
          if (!submitStarted.isCompleted) submitStarted.complete();
          return submitGate.future;
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );

    await submitStarted.future;
    stationContextCurrent = false; // The user selected station B.
    drafts.save(
      stationId: stationB,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    submitGate.complete(http.Response(
      jsonEncode({'id': 'accepted-on-server', 'status': 'submitted'}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 1);
    expect(submittedKey, isNotEmpty);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    expect(drafts.get(stationB, 'hourly')?.values['temperature'], 19);

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationA,
      'values': {'temperature': 28},
    });
    final retryIdentity = await identities.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationA,
    );
    expect(retryIdentity.idempotencyKey, submittedKey);

    api.close();
  });
  test('account switch while submit is pending preserves each account draft and original retry identity', () async {
    final submitStarted = Completer<void>();
    final submitGate = Completer<http.Response>();
    var accountContextCurrent = true;
    var submitCalls = 0;
    String? submittedKey;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          submittedKey = (body['idempotency_key'] ?? body['idempotencyKey']).toString();
          if (!submitStarted.isCompleted) submitStarted.complete();
          return submitGate.future;
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => accountContextCurrent,
    );

    await submitStarted.future;
    accountContextCurrent = false;
    drafts.setActiveAccountKey('account-B');
    drafts.save(
      stationId: stationA,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    submitGate.complete(http.Response(
      jsonEncode({'id': 'accepted-for-account-A', 'status': 'submitted'}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 1);
    expect(submittedKey, isNotEmpty);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 19);

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationA,
      'values': {'temperature': 28},
    });
    final retryIdentity = await identities.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationA,
    );
    expect(retryIdentity.idempotencyKey, submittedKey);

    api.close();
  });

  test('payload mutation during pending validation cannot change persisted draft or submitted payload', () async {
    final validationStarted = Completer<void>();
    final validationGate = Completer<http.Response>();
    final submitStarted = Completer<void>();
    Map<String, dynamic>? validationBody;
    Map<String, dynamic>? submittedBody;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(),
    );
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          validationBody = jsonDecode(request.body) as Map<String, dynamic>;
          validationStarted.complete();
          return validationGate.future;
        }
        if (request.url.path.endsWith('/observations')) {
          submittedBody = jsonDecode(request.body) as Map<String, dynamic>;
          submitStarted.complete();
          return http.Response('upstream unavailable', 503);
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );
    final nested = <String, Object?>{'label': 'original'};
    final samples = <Object?>[1, 2];
    final sourceValues = <String, Object?>{
      'temperature': 28,
      'metadata': <String, Object?>{'sensor': nested},
      'samples': samples,
    };

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: sourceValues,
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );
    await validationStarted.future;

    // Simulate editing the form while the validation response is delayed.
    sourceValues['temperature'] = 99;
    nested['label'] = 'mutated';
    samples[0] = 99;
    validationGate.complete(http.Response(
      jsonEncode({'isValid': true, 'issues': <Object>[]}),
      200,
    ));

    await submitStarted.future;
    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(validationBody!['values']['temperature'], '28');
    expect(submittedBody!['payload']['temperature'], 28);
    expect(
      submittedBody!['payload']['metadata']['sensor']['label'],
      'original',
    );
    expect(submittedBody!['payload']['samples'], [1, 2]);
    expect(drafts.get(stationA, 'hourly')!.values['temperature'], 28);
    expect(
      (drafts.get(stationA, 'hourly')!.values['metadata'] as Map)['sensor']['label'],
      'original',
    );

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationA,
      'values': {
        'metadata': {'sensor': {'label': 'original'}},
        'samples': [1, 2],
        'temperature': 28,
      },
    });
    final retry = await identities.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationA,
    );
    expect(retry.idempotencyKey, submittedBody!['idempotencyKey']);
    api.close();
  });


  test('station switch while validation is pending prevents the submit request', () async {
    final validationStarted = Completer<void>();
    final validationGate = Completer<http.Response>();
    var stationContextCurrent = true;
    var submitCalls = 0;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          if (!validationStarted.isCompleted) validationStarted.complete();
          return validationGate.future;
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );

    await validationStarted.future;
    stationContextCurrent = false; // The user selected station B.
    drafts.save(
      stationId: stationB,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    validationGate.complete(http.Response(
      jsonEncode({'isValid': true, 'issues': <Object>[]}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 0);

    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    expect(drafts.get(stationB, 'hourly')?.values['temperature'], 19);
    api.close();
  });


  test('account switch while validation is pending prevents the submit request', () async {
    final validationStarted = Completer<void>();
    final validationGate = Completer<http.Response>();
    var submitCalls = 0;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          if (!validationStarted.isCompleted) validationStarted.complete();
          return validationGate.future;
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    await validationStarted.future;
    drafts.setActiveAccountKey('account-B');
    drafts.save(
      stationId: stationA,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    validationGate.complete(http.Response(
      jsonEncode({'isValid': true, 'issues': <Object>[]}),
      200,
    ));

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 0);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 19);
    api.close();
  });


  test('account switch while access token is pending prevents validation and submit', () async {
    final tokenRequested = Completer<void>();
    final tokenGate = Completer<String>();
    var validationCalls = 0;
    var submitCalls = 0;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async {
        if (!tokenRequested.isCompleted) tokenRequested.complete();
        return tokenGate.future;
      },
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          validationCalls++;
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    await tokenRequested.future;
    drafts.setActiveAccountKey('account-B');
    drafts.save(
      stationId: stationA,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    tokenGate.complete('account-A-token');

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(validationCalls, 0);
    expect(submitCalls, 0);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 19);
    api.close();
  });


  test('station switch while access token is pending prevents validation and submit', () async {
    final tokenRequested = Completer<void>();
    final tokenGate = Completer<String>();
    var stationContextCurrent = true;
    var validationCalls = 0;
    var submitCalls = 0;

    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async {
        if (!tokenRequested.isCompleted) tokenRequested.complete();
        return tokenGate.future;
      },
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          validationCalls++;
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );

    await tokenRequested.future;
    stationContextCurrent = false;
    drafts.save(
      stationId: stationB,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    tokenGate.complete('account-A-token');

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(validationCalls, 0);
    expect(submitCalls, 0);
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    expect(drafts.get(stationB, 'hourly')?.values['temperature'], 19);
    api.close();
  });

  test('stale station context at invocation cannot write a draft or start network', () async {
    var networkCalls = 0;
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        networkCalls++;
        return http.Response('unexpected request', 500);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final outcome = await flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => false,
    );

    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('قبل بدء العملية'));
    expect(drafts.draftCount, 0);
    expect(networkCalls, 0);
    api.close();
  });

  test('account switch during initial durable draft write prevents network submission', () async {
    final backend = _GateDraftSecureBackend();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    var networkCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        networkCalls++;
        return http.Response('unexpected request', 500);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    await backend.writeStarted.future;
    drafts.setActiveAccountKey('account-B');
    backend.writeGate.complete();

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(networkCalls, 0);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationA, 'hourly'), isNull);
    api.close();
  });

  test('station switch during initial durable draft write prevents network submission', () async {
    final backend = _GateDraftSecureBackend();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    var stationContextCurrent = true;
    var networkCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        networkCalls++;
        return http.Response('unexpected request', 500);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: ObservationSubmissionIdentityStore(
        secureStore: MetraLocalSecureStore.forTesting(),
      ),
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );

    await backend.writeStarted.future;
    stationContextCurrent = false; // The selected station changed to B.
    backend.writeGate.complete();

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(networkCalls, 0);

    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    expect(drafts.get(stationB, 'hourly'), isNull);
    api.close();
  });

  test('account switch while durable retry identity is being written prevents submit', () async {
    final identityBackend = _GateDraftSecureBackend();
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    var submitCalls = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: identityBackend),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
    );

    await identityBackend.writeStarted.future;
    drafts.setActiveAccountKey('account-B');
    drafts.save(
      stationId: stationA,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    identityBackend.writeGate.complete();

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 0);

    drafts.setActiveAccountKey('account-A');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    drafts.setActiveAccountKey('account-B');
    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 19);

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationA,
      'values': {'temperature': 28},
    });
    final retry = await identities.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationA,
    );
    expect(retry.idempotencyKey, isNotEmpty);
    api.close();
  });


  test('station switch while durable retry identity is being written prevents submit', () async {
    final identityBackend = _GateDraftSecureBackend();
    var stationContextCurrent = true;
    var submitCalls = 0;
    final drafts = ObservationDraftStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(),
    )..setActiveAccountKey('account-A');
    await drafts.ensureLoaded();

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'account-A-token',
      client: MockClient((request) async {
        if (request.url.path.contains('/validate')) {
          return http.Response(
            jsonEncode({'isValid': true, 'issues': <Object>[]}),
            200,
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          return http.Response(
            jsonEncode({'id': 'unexpected', 'status': 'submitted'}),
            200,
          );
        }
        return http.Response('not found', 404);
      }),
      requestTimeout: const Duration(seconds: 5),
    );
    final identities = ObservationSubmissionIdentityStore(
      secureStore: MetraLocalSecureStore.forTesting(backend: identityBackend),
    );
    final flow = ObservationSubmitFlow(
      api: api,
      draftStore: drafts,
      identityStore: identities,
    );

    final pending = flow.validateAndSubmit(
      formType: 'hourly',
      stationId: stationA,
      values: {'temperature': 28},
      successMessageAr: 'تم',
      validationFallbackAr: 'فشل',
      stillCurrent: () => stationContextCurrent,
    );

    await identityBackend.writeStarted.future;
    stationContextCurrent = false; // The selected station changed to B.
    drafts.save(
      stationId: stationB,
      formType: 'hourly',
      values: {'temperature': 19},
    );
    await drafts.flush();
    identityBackend.writeGate.complete();

    final outcome = await pending;
    expect(outcome.succeeded, isFalse);
    expect(outcome.messageAr, contains('تغيّر الحساب أو سياق المحطة'));
    expect(submitCalls, 0);

    expect(drafts.get(stationA, 'hourly')?.values['temperature'], 28);
    expect(drafts.get(stationB, 'hourly')?.values['temperature'], 19);

    final fingerprint = jsonEncode({
      'formType': 'hourly',
      'stationId': stationA,
      'values': {'temperature': 28},
    });
    final retry = await identities.getOrCreate(
      accountScope: 'account-A',
      fingerprint: fingerprint,
      formType: 'hourly',
      stationId: stationA,
    );
    expect(retry.idempotencyKey, isNotEmpty);
    api.close();
  });

}
