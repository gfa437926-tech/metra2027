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
import 'package:metra_mobile/features/observations/phenomenon_observation_screen.dart';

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

  testWidgets('renders phenomenon form title and submit control', (tester) async {
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhenomenonObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('ظواهر'), findsWidgets);
    expect(find.byType(FilledButton), findsWidgets);
    api.close();
  });

  testWidgets(
    'empty submit is blocked by local form validation before server call',
    (tester) async {
      var networkCalls = 0;
      final api = apiWith((_) async {
        networkCalls++;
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
      final submit = find.byKey(const Key('metra-observation-submit'));
      if (submit.evaluate().isNotEmpty) {
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(networkCalls, 0);
      api.close();
    },
  );

  testWidgets('screen mounts with bound submit control for operator flow',
      (tester) async {
    final api = apiWith((_) async => http.Response('{}', 200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhenomenonObservationScreen(api: api, stationId: stationId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('metra-observation-submit')), findsOneWidget);
    api.close();
  });
}
