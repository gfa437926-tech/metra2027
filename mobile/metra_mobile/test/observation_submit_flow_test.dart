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
    await drafts.ensureLoaded();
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
    await drafts.ensureLoaded();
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
}
