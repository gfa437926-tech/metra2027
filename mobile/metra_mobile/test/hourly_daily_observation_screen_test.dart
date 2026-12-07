import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/observations/observation_submission_identity_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';
import 'package:metra_mobile/features/observations/daily_observation_screen.dart';
import 'package:metra_mobile/features/observations/hourly_observation_screen.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  MetraLocalSecureStore.useSharedPreferencesForTesting();

  const stationId = '11111111-1111-4111-8111-111111111111';

  setUp(() async {
    await ObservationDraftStore.instance.ensureLoaded();
    ObservationDraftStore.instance.setActiveAccountKey('screen-test-account');
    ObservationDraftStore.instance.clearAll();
    await ObservationDraftStore.instance.flush();
    ObservationSubmissionIdentityStore.instance.resetForTesting();
  });

  MetraApiClient apiWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'token',
    client: MockClient(handler),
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
    await tester.pump(const Duration(milliseconds: 100));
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
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('الرصد اليومي'), findsOneWidget);
    expect(find.text('التحقق وإرسال الرصد اليومي'), findsOneWidget);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final submit = find.text('التحقق وإرسال الرصد الساعي');
    await tester.ensureVisible(submit);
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
    await tester.pump(const Duration(milliseconds: 100));

    final submit = find.text('التحقق وإرسال الرصد الساعي');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    expect(validationResponse.isCompleted, isFalse);

    updateParent(() => selectedStation = nextStationId);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    validationResponse.complete(
      http.Response('{"isValid":true,"issues":[]}', 200),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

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
    await tester.pump(const Duration(milliseconds: 100));

      final submit = find.text('التحقق وإرسال الرصد الساعي');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await submitStarted.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TestFailure(
          'Observation submit never reached the network within 20s',
        ),
      );

      final submitControl = tester.widget<FilledButton>(
        find.byKey(const Key('metra-observation-submit')),
      );
      expect(submitControl.onPressed, isNull);
      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();
      expect(submitCalls, 1);

      updateParent(() => selectedStation = nextStationId);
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
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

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

      final submit = find.text('التحقق وإرسال الرصد الساعي');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await submitStarted.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TestFailure(
          'Observation submit never reached the network within 20s',
        ),
      );

      drafts.setActiveAccountKey('account-B');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is EditableText &&
              (widget.controller.text == '33' ||
                  widget.controller.text == '33.0'),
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
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      drafts.setActiveAccountKey('account-A');
      expect(drafts.get(stationId, 'hourly')?.values['dryTemp'],
          accountAValues['dryTemp']);
      drafts.setActiveAccountKey('account-B');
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

      final submit = find.text('التحقق وإرسال الرصد اليومي');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await submitStarted.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TestFailure(
          'Observation submit never reached the network within 20s',
        ),
      );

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
}
