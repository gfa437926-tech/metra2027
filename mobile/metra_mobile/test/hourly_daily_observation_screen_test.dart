import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/errors/metra_error_presenter.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:metra_mobile/core/observations/observation_submit_flow.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';
import 'package:metra_mobile/features/observations/daily_observation_screen.dart';
import 'package:metra_mobile/features/observations/hourly_observation_screen.dart';

final _observedApiPaths = <String>[];
final _submissionPhases = <String>[];
final _identityPhases = <String>[];

Map<String, Object?> _validValues(List<MetraObservationField> fields) {
  final values = <String, Object?>{};
  for (final field in fields) {
    final value = switch (field.kind) {
      MetraFieldKind.integer => () {
        final minimum = field.minimum?.toInt() ?? 0;
        final maximum = field.maximum?.toInt();
        return maximum != null && minimum > maximum ? maximum : minimum;
      }(),
      MetraFieldKind.decimal => () {
        final minimum = field.minimum ?? 0;
        final maximum = field.maximum;
        return maximum != null && minimum > maximum ? maximum : minimum;
      }(),
      MetraFieldKind.boolean => true,
      MetraFieldKind.date => '2026-11-23',
      MetraFieldKind.time => '12:00:00',
      MetraFieldKind.datetime => '2026-11-23T12:00:00',
      MetraFieldKind.choice =>
        field.choices.isEmpty ? 'test' : field.choices.first,
      MetraFieldKind.file => null,
      MetraFieldKind.text ||
      MetraFieldKind.phone ||
      MetraFieldKind.multiline => 'test',
    };
    if (value != null) values[field.id] = value;
  }
  return values;
}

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
    final visibleMessages = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .where((value) => value.contains('مطلوب') ||
            value.startsWith('أدخل') ||
            value.contains('يجب') ||
            value.contains('الحد الأدنى') ||
            value.contains('الحد الأقصى') ||
            value.contains('تعذر') ||
            value.contains('لم يتم') ||
            value.contains('تغيّر') ||
            value.contains('انتهت') ||
            value.contains('رفض'))
        .toList(growable: false);
    throw TestFailure(
      'Expected asynchronous observation request did not complete within $timeout. '
      'Visible field/operation messages: $visibleMessages. '
      'Observed API requests: $_observedApiPaths. '
      'Submission phases: $_submissionPhases. '
      'Identity store phases: $_identityPhases',
    );
  }
  if (failure != null) {
    Error.throwWithStackTrace(failure!, failureStack!);
  }
  await tester.pump();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _observedApiPaths.clear();
    _submissionPhases.clear();
    _identityPhases.clear();
    ObservationSubmitFlow.phaseObserverForTesting = _submissionPhases.add;
    ObservationSubmissionIdentityStore.phaseObserverForTesting = _identityPhases.add;
    // Keep the full observation form and its fixed footer in the viewport.
    // These tests exercise submission behavior, not nested scroll gestures.
    binding.window.physicalSizeTestValue = const Size(1440, 5000);
    binding.window.devicePixelRatioTestValue = 1;
  });

  tearDown(() {
    binding.window.clearPhysicalSizeTestValue();
    binding.window.clearDevicePixelRatioTestValue();
  });
  const stationId = '11111111-1111-4111-8111-111111111111';

  setUp(() async {
    // Each widget test gets its own secure-store adapter and persistence queue.
    // A pending write in one fake-async zone must not block the next test.
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    ObservationDraftStore.resetForTesting();
    await ObservationDraftStore.instance.ensureLoaded();
    ObservationDraftStore.instance.setActiveAccountKey('screen-test-account');
    ObservationDraftStore.instance.clearAll();
    await ObservationDraftStore.instance.flush();
    ObservationSubmissionIdentityStore.instance.resetForTesting();
  });

  MetraApiClient apiWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'token',
    client: MockClient((request) async {
      _observedApiPaths.add('${request.method} ${request.url.path}');
      return handler(request);
    }),
  );

  testWidgets('hourly screen shows title and configured submit label', (
    tester,
  ) async {
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('الرصد الساعي'), findsOneWidget);
    expect(find.text('التحقق وإرسال الرصد الساعي'), findsOneWidget);
    expect(find.byType(FilledButton), findsWidgets);
    api.close();
  });

  testWidgets('daily screen shows title and configured submit label', (
    tester,
  ) async {
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('الرصد اليومي'), findsOneWidget);
    expect(find.text('التحقق وإرسال الرصد اليومي'), findsOneWidget);
    api.close();
  });

  testWidgets('daily sample-data action populates a clearly marked local draft', (
    tester,
  ) async {
    var networkCalls = 0;
    final api = apiWith((_) async {
      networkCalls++;
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('daily-sample-data')));
    // Updating all daily field controllers can leave cursor/field tickers active;
    // advance only the frames needed for the local draft write.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final draft = ObservationDraftStore.instance.get(stationId, 'daily');
    expect(draft, isNotNull);
    expect(draft!.values['minTemp'], '12.3');
    expect(draft.values['maxTemp'], '28.4');
    expect(draft.values['responsibilityAgreement'], isTrue);
    expect(
      draft.values['observerNotes'],
      contains('بيانات تجريبية للتدريب فقط'),
    );
    expect(networkCalls, 0);
    api.close();
  });

  testWidgets('daily preview displays saved fields without submitting', (
    tester,
  ) async {
    var networkCalls = 0;
    final api = apiWith((_) async {
      networkCalls++;
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byKey(const Key('daily-sample-data')));
    // Updating all daily field controllers can leave cursor/field tickers active;
    // advance only the frames needed for the local draft write.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('daily-preview-report')));
    // A bounded frame advance is sufficient for the dialog transition and
    // avoids waiting on unrelated form animations/cursor tickers.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('معاينة النشرة اليومية'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('درجة الحرارة الصغرى'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('معاينة محلية للمراجعة فقط'), findsOneWidget);
    expect(networkCalls, 0);
    await tester.tap(find.text('إغلاق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    api.close();
  });

  testWidgets('hourly empty submit is blocked before network', (tester) async {
    var networkCalls = 0;
    final api = apiWith((_) async {
      networkCalls++;
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    // Initial form rendering does not require settling repeating field
    // animations; advance a bounded frame window instead.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final submit = find.byKey(const Key('metra-observation-submit'));
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(networkCalls, 0);
    api.close();
  });

  testWidgets('late hourly validation cannot submit after station switch', (
    tester,
  ) async {
    const nextStationId = '22222222-2222-4222-8222-222222222222';
    final validationResponse = Completer<http.Response>();
    var submitCalls = 0;
    final api = apiWith((request) async {
      if (request.url.path.endsWith('/observations/hourly/validate')) {
        return validationResponse.future;
      }
      if (request.url.path.endsWith('/observations')) {
        submitCalls++;
        return http.Response('{}', 201);
      }
      return http.Response('{}', 200);
    });

    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: _validValues(ObservationFieldCatalogs.hourly),
    );

    var selectedStation = stationId;
    late StateSetter updateParent;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            updateParent = setState;
            return Scaffold(
              body: HourlyObservationScreen(
                api: api,
                stationId: selectedStation,
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final submit = find.byKey(const Key('metra-observation-submit'));
    await tester.tap(submit);
    await tester.pump();
    expect(validationResponse.isCompleted, isFalse);

    updateParent(() => selectedStation = nextStationId);
    // Validation is deliberately unresolved while the station changes. Do
    // not wait for global animation quiescence in a race test; advance only
    // the frames needed to rebuild the new station form.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    validationResponse.complete(
      http.Response('{"isValid":true,"issues":[]}', 200),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(submitCalls, 0);
    expect(ObservationDraftStore.instance.get(stationId, 'hourly'), isNotNull);
    expect(ObservationDraftStore.instance.get(nextStationId, 'hourly'), isNull);
    api.close();
  });

  testWidgets(
    'late hourly submit response after station switch cannot clear or message new station',
    (tester) async {
      const nextStationId = '22222222-2222-4222-8222-222222222222';
      final submitStarted = Completer<void>();
      final submitResponse = Completer<http.Response>();
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/hourly/validate')) {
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

      final submittedValues = _validValues(ObservationFieldCatalogs.hourly);
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'hourly',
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
                body: HourlyObservationScreen(
                  api: api,
                  stationId: selectedStation,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      // The submit control is fixed in the form footer and already visible;
      // tap its stable key instead of asking ensureVisible to scroll the
      // nested observation form during a pending-submit race.
      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, submitStarted.future);

      updateParent(() => selectedStation = nextStationId);
      // The previous request intentionally remains pending; avoid
      // pumpAndSettle while its loading indicator is animating.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        ObservationDraftStore.instance.get(stationId, 'hourly'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'hourly'),
        isNull,
      );

      submitResponse.complete(
        http.Response(
          '{"id":"accepted-old-station","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      // The late accepted response belongs to the old station context. It
      // must not clear drafts, show success, or mutate the newly selected form.
      expect(
        ObservationDraftStore.instance.get(stationId, 'hourly'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'hourly'),
        isNull,
      );
      expect(
        find.textContaining('أُرسلت الرصدة الساعية إلى الخادم'),
        findsNothing,
      );
      expect(find.text('الرصد الساعي'), findsOneWidget);
      api.close();
    },
  );


  testWidgets(
    'hourly form reloads the new account draft and ignores the old pending response',
    (tester) async {
      final drafts = ObservationDraftStore.instance;
      final accountAValues = _validValues(ObservationFieldCatalogs.hourly);
      final accountBValues = Map<String, Object?>.from(accountAValues)
        ..['dryTemp'] = '33';
      drafts.setActiveAccountKey('account-A');
      drafts.save(
        stationId: stationId,
        formType: 'hourly',
        values: accountAValues,
      );
      await drafts.flush();
      drafts.setActiveAccountKey('account-B');
      drafts.save(
        stationId: stationId,
        formType: 'hourly',
        values: accountBValues,
      );
      await drafts.flush();
      drafts.setActiveAccountKey('account-A');

      final submitStarted = Completer<void>();
      final submitResponse = Completer<http.Response>();
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/hourly/validate')) {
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

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HourlyObservationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, submitStarted.future);

      drafts.setActiveAccountKey('account-B');
      // Keep the old submit pending while the account-scoped form reloads.
      // pumpAndSettle would wait forever on the active loading animation.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (widget) => widget is EditableText && (widget.controller.text == '33' || widget.controller.text == '33.0'),
        ),
        findsOneWidget,
      );

      submitResponse.complete(
        http.Response(
          '{"id":"accepted-account-A","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      drafts.setActiveAccountKey('account-A');
      expect(drafts.get(stationId, 'hourly')?.values['dryTemp'],
          accountAValues['dryTemp']);
      drafts.setActiveAccountKey('account-B');
      // This fixture intentionally stores a string; the durable draft must
      // preserve its original value type rather than coerce it to a number.
      expect(drafts.get(stationId, 'hourly')?.values['dryTemp'], '33');
      expect(
        find.textContaining('أُرسلت الرصدة الساعية إلى الخادم'),
        findsNothing,
      );
      api.close();
    },
  );

  testWidgets(
    'daily form reloads the new account draft and ignores the old pending response',
    (tester) async {
      final drafts = ObservationDraftStore.instance;
      final accountAValues = _validValues(ObservationFieldCatalogs.daily);
      final accountBValues = Map<String, Object?>.from(accountAValues)
        ..['minTemp'] = '12.5';
      drafts.setActiveAccountKey('account-A');
      drafts.save(
        stationId: stationId,
        formType: 'daily',
        values: accountAValues,
      );
      await drafts.flush();
      drafts.setActiveAccountKey('account-B');
      drafts.save(
        stationId: stationId,
        formType: 'daily',
        values: accountBValues,
      );
      await drafts.flush();
      drafts.setActiveAccountKey('account-A');

      final submitStarted = Completer<void>();
      final submitResponse = Completer<http.Response>();
      var submitCalls = 0;
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/daily/validate')) {
          return http.Response(
            '{"isValid":true,"issues":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          if (!submitStarted.isCompleted) submitStarted.complete();
          return submitResponse.future;
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DailyObservationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, submitStarted.future);

      final pendingSubmit = tester.widget<FilledButton>(
        find.byKey(const Key('metra-observation-submit')),
      );
      expect(pendingSubmit.onPressed, isNull);
      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      expect(submitCalls, 1);

      drafts.setActiveAccountKey('account-B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText && widget.controller.text == '12.5',
        ),
        findsOneWidget,
      );

      submitResponse.complete(
        http.Response(
          '{"id":"accepted-daily-account-A","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      drafts.setActiveAccountKey('account-A');
      expect(
        drafts.get(stationId, 'daily')?.values['minTemp'],
        accountAValues['minTemp'],
      );
      drafts.setActiveAccountKey('account-B');
      expect(drafts.get(stationId, 'daily')?.values['minTemp'], '12.5');
      expect(
        find.textContaining('أُرسلت الرصدة اليومية إلى الخادم'),
        findsNothing,
      );
      api.close();
    },
  );

  testWidgets(
    'new station can submit while previous station request remains pending',
    (tester) async {
      const nextStationId = '22222222-2222-4222-8222-222222222222';
      final firstSubmitStarted = Completer<void>();
      final firstSubmitResponse = Completer<http.Response>();
      final secondSubmitStarted = Completer<void>();
      var submitCalls = 0;
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/hourly/validate')) {
          return http.Response(
            '{"isValid":true,"issues":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          if (submitCalls == 1) {
            firstSubmitStarted.complete();
            return firstSubmitResponse.future;
          }
          if (submitCalls == 2) {
            secondSubmitStarted.complete();
            return http.Response(
              '{"id":"accepted-station-b","status":"submitted"}',
              201,
              headers: {'content-type': 'application/json'},
            );
          }
        }
        return http.Response('{}', 404);
      });

      final stationAValues = _validValues(ObservationFieldCatalogs.hourly);
      final stationBValues = Map<String, Object?>.from(stationAValues)
        ..['dryTemp'] = 34.0;
      final drafts = ObservationDraftStore.instance;
      drafts.save(
        stationId: stationId,
        formType: 'hourly',
        values: stationAValues,
      );
      drafts.save(
        stationId: nextStationId,
        formType: 'hourly',
        values: stationBValues,
      );
      await drafts.flush();

      var selectedStation = stationId;
      late StateSetter updateParent;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              updateParent = setState;
              return Scaffold(
                body: HourlyObservationScreen(
                  api: api,
                  stationId: selectedStation,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, firstSubmitStarted.future);

      updateParent(() => selectedStation = nextStationId);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final newStationSubmit = tester.widget<FilledButton>(
        find.byKey(const Key('metra-observation-submit')),
      );
      expect(newStationSubmit.onPressed, isNotNull);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText &&
              (widget.controller.text == '34' ||
                  widget.controller.text == '34.0'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, secondSubmitStarted.future);
      expect(submitCalls, 2);

      // Complete the old station request after station B has already been
      // submitted. Its late response must not clear or message station B.
      firstSubmitResponse.complete(http.Response(
        '{"id":"accepted-station-a","status":"submitted"}',
        201,
        headers: {'content-type': 'application/json'},
      ));
      await tester.pump();
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

      expect(drafts.get(stationId, 'hourly'), isNotNull);
      expect(drafts.get(nextStationId, 'hourly'), isNull);
      expect(
        find.textContaining('أُرسلت الرصدة الساعية إلى الخادم'),
        findsOneWidget,
      );
      api.close();
    },
  );

  testWidgets('daily empty submit is blocked before network', (tester) async {
    var networkCalls = 0;
    final api = apiWith((_) async {
      networkCalls++;
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final submit = find.text('التحقق وإرسال الرصد اليومي');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(networkCalls, 0);
    api.close();
  });

  testWidgets(
    'late daily submit response after station switch cannot clear or message new station',
    (tester) async {
      const nextStationId = '22222222-2222-4222-8222-222222222222';
      final submitStarted = Completer<void>();
      final submitResponse = Completer<http.Response>();
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/daily/validate')) {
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

      final submittedValues = _validValues(ObservationFieldCatalogs.daily);
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'daily',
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
                body: DailyObservationScreen(
                  api: api,
                  stationId: selectedStation,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      await _pumpUntil(tester, submitStarted.future);

      updateParent(() => selectedStation = nextStationId);
      // The previous request intentionally remains pending; avoid
      // pumpAndSettle while its loading indicator is animating.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        ObservationDraftStore.instance.get(stationId, 'daily'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'daily'),
        isNull,
      );

      submitResponse.complete(
        http.Response(
          '{"id":"accepted-old-daily-station","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      // A late response from the previous station must not clear its draft,
      // display success in the new station, or mutate the newly selected form.
      expect(
        ObservationDraftStore.instance.get(stationId, 'daily'),
        isNotNull,
      );
      expect(
        ObservationDraftStore.instance.get(nextStationId, 'daily'),
        isNull,
      );
      expect(
        find.textContaining('أُرسلت الرصدة اليومية إلى الخادم'),
        findsNothing,
      );
      expect(find.text('الرصد اليومي'), findsOneWidget);
      api.close();
    },
  );

  testWidgets(
    'hourly restores local draft banner without claiming server save',
    (tester) async {
      ObservationDraftStore.instance.save(
        stationId: stationId,
        formType: 'hourly',
        values: const {'dryTemp': 21.5, 'utcTime': '09'},
      );
      final api = apiWith((_) async => http.Response('{}', 200));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HourlyObservationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('مسودة محلية فقط'), findsOneWidget);
      expect(find.text('تجاهل المسودة المحلية'), findsOneWidget);
      api.close();
    },
  );

  testWidgets('discarding hourly draft clears banner and store', (
    tester,
  ) async {
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: const {'dryTemp': 21.5},
    );
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('تجاهل المسودة المحلية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Confirm dialog required before draft is cleared.
    expect(find.text('تجاهل المسودة المحلية؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'تجاهل المسودة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('مسودة محلية فقط'), findsNothing);
    expect(ObservationDraftStore.instance.get(stationId, 'hourly'), isNull);
    api.close();
  });

  test(
    'client converts local observedAt offset to UTC ISO for hourly submit',
    () async {
      late http.Request captured;
      final api = apiWith((request) async {
        captured = request;
        return http.Response('{}', 201);
      });
      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: 'hourly-utc-key',
        observationType: 'hourly',
        observedAt: DateTime.parse('2026-11-16T15:30:00+03:00'),
        payload: const {'utcTime': '12'},
        submit: true,
      );
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['observedAt'], '2026-11-16T12:30:00.000Z');
      expect(body['observationType'], 'hourly');
      api.close();
    },
  );

  test(
    'client converts local observedAt offset to UTC ISO for daily submit',
    () async {
      late http.Request captured;
      final api = apiWith((request) async {
        captured = request;
        return http.Response('{}', 201);
      });
      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: 'daily-utc-key',
        observationType: 'daily',
        observedAt: DateTime.parse('2026-11-16T03:00:00+03:00'),
        payload: const {'currentDate': '2026-11-16'},
        submit: true,
      );
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['observedAt'], '2026-11-16T00:00:00.000Z');
      expect(body['observationType'], 'daily');
      api.close();
    },
  );

  test('403 on hourly submit yields Arabic displayMessage without status code leak pattern', () async {
    final api = apiWith((_) async => http.Response('forbidden', 403));
    try {
      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: 'k403',
        observationType: 'hourly',
        observedAt: DateTime.utc(2026, 11, 16),
        payload: const {'utcTime': '00'},
        submit: true,
      );
      fail('expected MetraApiException');
    } on MetraApiException catch (error) {
      expect(error.statusCode, 403);
      expect(MetraErrorPresenter.submitMessage(error), isNot(contains('403')));
      expect(MetraErrorPresenter.submitMessage(error), isNot(contains('forbidden')));
      expect(
        MetraErrorPresenter.submitMessage(error),
        anyOf(contains('صلاحية'), contains('جلسة'), contains('الدخول')),
      );
    }
    api.close();
  });

  test('409 conflict maps to Arabic operator message for daily', () async {
    final api = apiWith((_) async => http.Response('{}', 409));
    try {
      await api.submitObservation(
        stationId: stationId,
        idempotencyKey: 'k409',
        observationType: 'daily',
        observedAt: DateTime.utc(2026, 11, 16),
        payload: const {'currentDate': '2026-11-16'},
        submit: true,
      );
      fail('expected MetraApiException');
    } on MetraApiException catch (error) {
      expect(error.statusCode, 409);
      expect(
        MetraErrorPresenter.submitMessage(error),
        anyOf(contains('تعارض'), contains('مسبقاً'), contains('مُرسلة')),
      );
    }
    api.close();
  });

  testWidgets('hourly reloads station-scoped draft when stationId changes', (
    tester,
  ) async {
    const otherStation = '22222222-2222-4222-8222-222222222222';
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: const {'dryTemp': 21},
    );
    ObservationDraftStore.instance.save(
      stationId: otherStation,
      formType: 'hourly',
      values: const {'dryTemp': 33},
    );

    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('مسودة محلية فقط'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: otherStation),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // Draft for the new station is restored; values are station-isolated.
    expect(find.textContaining('مسودة محلية فقط'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is EditableText && widget.controller.text == '33',
      ),
      findsOneWidget,
    );
    api.close();
  });

  testWidgets('hourly submit button disables while request is in flight', (
    tester,
  ) async {
    var validateCalls = 0;
    final api = apiWith((request) async {
      if (request.url.path.contains('/validate')) {
        validateCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response(
          '{"isValid":false,"issues":[{"field":"x","message":"حقل غير صالح"}]}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });
    await ObservationDraftStore.instance.ensureLoaded();
    ObservationDraftStore.instance.save(
      stationId: stationId,
      formType: 'hourly',
      values: _validValues(ObservationFieldCatalogs.hourly),
    );
    await ObservationDraftStore.instance.flush();
    expect(
      ObservationDraftStore.instance.get(stationId, 'hourly'),
      isNotNull,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HourlyObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final submit = find.text('التحقق وإرسال الرصد الساعي');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    // While in-flight the label switches to the loading state.
    expect(find.text('جارٍ الإرسال...'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(validateCalls, greaterThanOrEqualTo(1));
    api.close();
  });

  testWidgets(
    'new account can submit while previous account request remains pending',
    (tester) async {
      final drafts = ObservationDraftStore.instance;
      final accountAValues = _validValues(ObservationFieldCatalogs.hourly);
      final accountBValues = Map<String, Object?>.from(accountAValues)
        ..['dryTemp'] = 35;
      drafts.setActiveAccountKey('account-A');
      drafts.save(stationId: stationId, formType: 'hourly', values: accountAValues);
      await drafts.flush();
      drafts.setActiveAccountKey('account-B');
      drafts.save(stationId: stationId, formType: 'hourly', values: accountBValues);
      await drafts.flush();
      drafts.setActiveAccountKey('account-A');

      final firstSubmitStarted = Completer<void>();
      final firstSubmitResponse = Completer<http.Response>();
      final secondSubmitStarted = Completer<void>();
      var submitCalls = 0;
      final api = apiWith((request) async {
        if (request.url.path.endsWith('/observations/hourly/validate')) {
          return http.Response(
            '{"isValid":true,"issues":[]}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/observations')) {
          submitCalls++;
          if (submitCalls == 1) {
            firstSubmitStarted.complete();
            return firstSubmitResponse.future;
          }
          if (submitCalls == 2) {
            secondSubmitStarted.complete();
            return http.Response(
              '{"id":"accepted-account-b","status":"submitted"}',
              201,
              headers: {'content-type': 'application/json'},
            );
          }
        }
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HourlyObservationScreen(api: api, stationId: stationId),
          ),
        ),
      );
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
      final submitKey = find.byKey(const Key('metra-observation-submit'));
      await tester.ensureVisible(submitKey);
      await tester.tap(submitKey);
      await tester.pump();
      await _pumpUntil(tester, firstSubmitStarted.future);

      drafts.setActiveAccountKey('account-B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (widget) => widget is EditableText && widget.controller.text == '35',
        ),
        findsOneWidget,
      );
      final accountBButton = tester.widget<FilledButton>(submitKey);
      expect(accountBButton.onPressed, isNotNull);
      await tester.ensureVisible(submitKey);
      await tester.tap(submitKey);
      await tester.pump();
      await _pumpUntil(tester, secondSubmitStarted.future);
      expect(submitCalls, 2);

      firstSubmitResponse.complete(
        http.Response(
          '{"id":"accepted-account-a","status":"submitted"}',
          201,
          headers: {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

      drafts.setActiveAccountKey('account-A');
      expect(drafts.get(stationId, 'hourly')?.values['dryTemp'],
          accountAValues['dryTemp']);
      drafts.setActiveAccountKey('account-B');
      expect(drafts.get(stationId, 'hourly'), isNull);
      expect(
        find.textContaining('أُرسلت الرصدة الساعية إلى الخادم'),
        findsOneWidget,
      );
      api.close();
    },
  );

}
