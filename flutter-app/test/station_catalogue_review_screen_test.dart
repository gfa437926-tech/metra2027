import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/stations/station_catalogue_review_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  testWidgets('catalogue reviewer sees pending stations and submits an audited decision',
      (tester) async {
    var directoryReads = 0;
    Map<String, dynamic>? reviewBody;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/stations') {
        directoryReads++;
        final rows = directoryReads == 1
            ? [
                {
                  'id': stationId,
                  'local_station_code': 'ST-001',
                  'name_ar': 'محطة معلّقة',
                  'name_en': 'Pending station',
                  'station_type': 'classic',
                  'operational_status': 'unverified',
                  'approval_status': 'pending',
                  'is_demo': false,
                  'station_coordinates': <Map<String, dynamic>>[],
                },
                {
                  'id': '22222222-2222-4222-8222-222222222222',
                  'local_station_code': 'ST-002',
                  'name_ar': 'محطة معتمدة',
                  'name_en': 'Approved station',
                  'station_type': 'automatic',
                  'operational_status': 'active',
                  'approval_status': 'approved',
                  'is_demo': false,
                  'station_coordinates': <Map<String, dynamic>>[],
                },
              ]
            : <Map<String, dynamic>>[];
        return http.Response.bytes(
          utf8.encode(jsonEncode(rows)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' && request.url.path == '/api/v1/stations/$stationId/review') {
        reviewBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'status': 'committed'}), 200);
      }
      return http.Response('not_found', 404);
    });

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'catalogue-review-token',
      client: client,
    );

    await tester.pumpWidget(MaterialApp(
      home: StationCatalogueReviewScreen(api: api),
    ));
    await tester.pumpAndSettle();

    expect(find.text('محطة معلّقة'), findsOneWidget);
    expect(find.text('محطة معتمدة'), findsNothing);

    await tester.tap(find.text('اعتماد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'تم التحقق من بيانات المحطة');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    expect(reviewBody, isNotNull);
    expect(reviewBody?['expectedStatus'], 'pending');
    expect(reviewBody?['decision'], 'approved');
    expect(reviewBody?['reason'], 'تم التحقق من بيانات المحطة');
    expect(directoryReads, 2, reason: 'the screen must refresh the catalogue after a saved decision');
    expect(find.text('تم إرسال قرار المحطة إلى الخادم.'), findsOneWidget);
    api.close();
  });
}
