import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/material.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/features/observations/phenomenon_observation_screen.dart';

Future<void> _pumpUntil(
  WidgetTester tester,
  Future<void> future, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  var completed = false;
  Object? failure;
  StackTrace? failureStack;
  future.then((_) {
    completed = true;
  }, onError: (Object error, StackTrace stack) {
    failure = error;
    failureStack = stack;
    completed = true;
  });

  const interval = Duration(milliseconds: 50);
  var elapsed = Duration.zero;
  while (!completed && elapsed < timeout) {
    await tester.pump(interval);
    elapsed += interval;
  }
  if (!completed) {
    throw TestFailure(
      'Expected phenomenon submission did not reach the network within $timeout',
    );
  }
  if (failure != null) Error.throwWithStackTrace(failure!, failureStack!);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const stationId = '11111111-1111-4111-8111-111111111111';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    ObservationDraftStore.resetForTesting();
    await ObservationDraftStore.instance.ensureLoaded();
    ObservationDraftStore.instance.setActiveAccountKey('phenomenon-screen-test-account');
    ObservationDraftStore.instance.clearAll();
    await ObservationDraftStore.instance.flush();
    ObservationSubmissionIdentityStore.instance.resetForTesting();
  });

  MetraApiClient apiWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'token',
    client: MockClient(handler),
  );

  testWidgets('renders phenomenon form title and submit control', (
    tester,
  ) async {
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhenomenonObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بلاغ ظاهرة جوية'), findsOneWidget);
    expect(find.text('التحقق وإرسال بلاغ الظاهرة'), findsOneWidget);
    expect(find.byType(FilledButton), findsWidgets);
    api.close();
  });

  testWidgets(
    'empty submit is blocked by local form validation before server call',
    (tester) async {
      var validateCalls = 0;
      var submitCalls = 0;
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/phenomena/validate')) validateCalls++;
        if (request.url.path.contains('/stations/') &&
            request.url.path.endsWith('/observations')) {
          submitCalls++;
        }
        return http.Response('{}', 200);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PhenomenonObservationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final submit = find.text('التحقق وإرسال بلاغ الظاهرة');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(validateCalls, 0);
      expect(submitCalls, 0);
      api.close();
    },
  );

  testWidgets('screen mounts with bound submit control for operator flow', (
    tester,
  ) async {
    final api = apiWith((_) async => http.Response('forbidden', 403));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhenomenonObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بلاغ ظاهرة جوية'), findsOneWidget);
    expect(find.text('التحقق وإرسال بلاغ الظاهرة'), findsOneWidget);
    api.close();
  });
  testWidgets(
    'discard confirmation cannot clear a different station draft after station switch',
    (tester) async {
      const nextStationId = '22222222-2222-4222-8222-222222222222';
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'phenomenon',
        values: const {'phenomenonType': 'rain'},
      );
      ObservationDraftStore.instance.save(
        stationId: nextStationId,
        formType: 'phenomenon',
        values: const {'phenomenonType': 'wind'},
      );

      var selectedStation = stationId;
      late StateSetter updateParent;
      final api = apiWith((_) async => http.Response('{}', 200));
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateParent = setState;
              return Scaffold(
                body: PhenomenonObservationScreen(
                  api: api,
                  stationId: selectedStation,
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('تجاهل المسودة المحلية'));
      await tester.pumpAndSettle();
      expect(find.text('تجاهل المسودة المحلية؟'), findsOneWidget);

      updateParent(() => selectedStation = nextStationId);
      // Keep the old request pending without waiting for its progress spinner.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.widgetWithText(FilledButton, 'تجاهل المسودة'));
      await tester.pumpAndSettle();

      expect(
        ObservationDraftStore.instance.get(stationId, 'phenomenon'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'phenomenon'),
        isNotNull,
      );
      api.close();
    },
  );

  testWidgets(
    'late phenomenon submit response after station switch preserves old draft and does not message new station',
    (tester) async {
      const nextStationId = '22222222-2222-4222-8222-222222222222';
      final submitStarted = Completer<void>();
      final submitResponse = Completer<http.Response>();
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/phenomena/validate')) {
          return http.Response(
            '{"isValid":true,"issues":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/observations')) {
          if (!submitStarted.isCompleted) submitStarted.complete();
          return submitResponse.future;
        }
        return http.Response('{}', 404);
      });

      const submittedValues = <String, Object?>{
        'phenomenonType': 'rain',
        'phenomenonDate': '2026-11-23',
        'startTime': '12:00:00',
        'responsibilityAgreement': true,
      };
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'phenomenon',
        values: submittedValues,
      );
      await ObservationDraftStore.instance.flush();

      var selectedStation = stationId;
      late StateSetter updateParent;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateParent = setState;
              return Scaffold(
                body: PhenomenonObservationScreen(
                  api: api,
                  stationId: selectedStation,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final submit = find.byKey(const Key('metra-observation-submit'));
      await tester.tap(submit);
      await tester.pump();
      await _pumpUntil(tester, submitStarted.future);

      updateParent(() => selectedStation = nextStationId);
      // The old submit remains pending by design. Advance only the frames
      // needed to rebuild the newly selected station; pumpAndSettle can wait
      // indefinitely on progress/field animations during an in-flight request.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        ObservationDraftStore.instance.get(stationId, 'phenomenon'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'phenomenon'),
        isNull,
      );

      submitResponse.complete(
        http.Response(
          '{"id":"accepted-old-phenomenon-station","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(
        ObservationDraftStore.instance.get(stationId, 'phenomenon'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'phenomenon'),
        isNull,
      );
      expect(
        find.textContaining('أُرسل بلاغ الظاهرة إلى الخادم'),
        findsNothing,
      );
      expect(find.text('بلاغ ظاهرة جوية'), findsOneWidget);
      api.close();
    },
  );


  testWidgets(
    'replacing API client invalidates pending validation and uses the new client',
    (tester) async {
      final oldValidationStarted = Completer<void>();
      final oldValidationResponse = Completer<http.Response>();
      var oldSubmitCalls = 0;
      var newValidationCalls = 0;
      var newSubmitCalls = 0;

      final oldApi = apiWith((request) async {
        if (request.url.path.endsWith('/observations/phenomena/validate')) {
          if (!oldValidationStarted.isCompleted) {
            oldValidationStarted.complete();
          }
          return oldValidationResponse.future;
        }
        if (request.url.path.endsWith('/observations')) oldSubmitCalls++;
        return http.Response('{}', 200);
      });
      final newApi = apiWith((request) async {
        if (request.url.path.endsWith('/observations/phenomena/validate')) {
          newValidationCalls++;
          return http.Response(
            '{"isValid":true,"issues":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/observations')) {
          newSubmitCalls++;
          return http.Response(
            '{"id":"new-api-submission","status":"submitted"}',
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });

      const submittedValues = <String, Object?>{
        'phenomenonType': 'rain',
        'phenomenonDate': '2026-11-23',
        'startTime': '12:00:00',
        'responsibilityAgreement': true,
      };
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'phenomenon',
        values: submittedValues,
      );
      await ObservationDraftStore.instance.flush();

      Widget screen(MetraApiClient api) => MaterialApp(
            home: Scaffold(
              body: PhenomenonObservationScreen(
                api: api,
                stationId: stationId,
              ),
            ),
          );

      await tester.pumpWidget(screen(oldApi));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final submit = find.byKey(const Key('metra-observation-submit'));
      await tester.tap(submit);
      await tester.pump();
      await _pumpUntil(tester, oldValidationStarted.future);

      await tester.pumpWidget(screen(newApi));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      oldValidationResponse.complete(
        http.Response(
          '{"isValid":true,"issues":[]}',
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(oldSubmitCalls, 0);
      expect(find.textContaining('أُرسل بلاغ الظاهرة إلى الخادم'), findsNothing);

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pumpAndSettle();

      expect(newValidationCalls, 1);
      expect(newSubmitCalls, 1);
      oldApi.close();
      newApi.close();
    },
  );

}
