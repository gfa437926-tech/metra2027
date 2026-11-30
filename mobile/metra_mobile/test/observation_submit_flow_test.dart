import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/observations/observation_submit_flow.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  setUp(() {
    ObservationDraftStore.instance.clearAll();
  });

  MetraApiClient clientWith(MockClientHandler handler) => MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'token',
    client: MockClient(handler),
  );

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
}
