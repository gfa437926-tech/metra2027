import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/observations/returned_observations_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';
  const observationId = '22222222-2222-4222-8222-222222222222';

  http.Response jsonResponse(Object? value) => http.Response.bytes(
        utf8.encode(jsonEncode(value)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  Map<String, dynamic> returnedRecord() => {
        'id': observationId,
        'station_id': stationId,
        'observation_type': 'daily',
        'observed_at': '2026-11-03T12:00:00Z',
        'updated_at': '2026-11-03T14:00:00Z',
        'status': 'returned',
        'review_note': 'أكمل قيمة درجة الحرارة العظمى',
        'payload': {
          'currentDate': '2026-11-03',
          'minTemp': '-05.3',
          'maxTemp': '25.7',
          'precipitation': '012.5',
          'snowThickness': '015',
          'evaporation': '12.5',
          'sunshineDuration': '08.5',
          'sunshinePercentage': '075',
          'maxGustSpeed': '36',
          'maxGustDirection': '36',
          'maxGustTime': '08.5',
          'maxHumidity': '100',
          'maxHumidityTime': '12.5',
          'minHumidity': '99',
          'minHumidityTime': '06.5',
          'responsibilityAgreement': true,
        },
      };

  testWidgets('shows the returned record and reviewer correction note', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        expect(request.url.path,
            '/api/v1/stations/$stationId/observations/returned');
        return jsonResponse([returnedRecord()]);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ReturnedObservationsScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();

    expect(find.text('النشرات المعادة للتصحيح'), findsOneWidget);
    expect(find.text('نشرة يومية'), findsOneWidget);
    expect(find.text('أكمل قيمة درجة الحرارة العظمى'), findsOneWidget);
    expect(find.text('تصحيح وإعادة الإرسال'), findsOneWidget);
    api.close();
  });

  testWidgets('edits and resubmits the same returned observation, then refreshes the list',
      (tester) async {
    var returnedQueueCalls = 0;
    late http.Request resubmitRequest;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/observations/returned')) {
          returnedQueueCalls++;
          return jsonResponse(
            returnedQueueCalls == 1 ? [returnedRecord()] : [],
          );
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/resubmit')) {
          resubmitRequest = request;
          return http.Response(jsonEncode({
            'id': observationId,
            'status': 'submitted',
            'replayed': false,
          }), 200);
        }
        return http.Response('not found', 404);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: ReturnedObservationsScreen(api: api, stationId: stationId),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تصحيح وإعادة الإرسال'));
    await tester.pumpAndSettle();
    expect(find.text('تصحيح النشرة اليومية'), findsOneWidget);

    final maxTemperatureField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'درجة الحرارة العظمى',
    );
    expect(maxTemperatureField, findsOneWidget);
    await tester.enterText(maxTemperatureField, '28.5');
    await tester.tap(find.text('إعادة إرسال السجل نفسه للمراجعة'));
    await tester.pumpAndSettle();

    expect(resubmitRequest.method, 'POST');
    expect(
      resubmitRequest.url.path,
      '/api/v1/stations/$stationId/observations/$observationId/resubmit',
    );
    final body = jsonDecode(resubmitRequest.body) as Map<String, dynamic>;
    expect(body['observationType'], 'daily');
    expect((body['payload'] as Map)['maxTemp'], 28.5);
    expect((body['payload'] as Map)['responsibilityAgreement'], isTrue);
    expect(returnedQueueCalls, 2);
    expect(find.text('لا توجد نشرات معادة للتصحيح'), findsOneWidget);
    api.close();
  });
}
