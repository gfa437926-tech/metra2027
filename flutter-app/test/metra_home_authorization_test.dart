import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/home/metra_home.dart';

const _stationId = '11111111-1111-4111-8111-111111111111';

Future<void> _openMoreWithCapabilities(
  WidgetTester tester, {
  required http.Response capabilityResponse,
}) async {
  final api = MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'role-route-test-token',
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/stations' &&
          request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': _stationId,
              'local_station_code': 'TST-01',
              'name_ar': 'محطة الاختبار',
              'name_en': 'Test station',
              'station_type': 'classic',
              'operational_status': 'active',
              'approval_status': 'approved',
              'is_demo': false,
              'station_coordinates': [],
            },
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path ==
          '/api/v1/stations/$_stationId/capabilities') {
        return capabilityResponse;
      }
      return http.Response(
        jsonEncode({'error': 'unexpected_test_route'}),
        404,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );

  await tester.pumpWidget(MaterialApp(home: MetraHome(api: api)));
  await tester.pumpAndSettle();

  await tester.tap(find.text('المحطات'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('القائمة'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('محطة الاختبار'));
  await tester.pumpAndSettle();
  // Selecting a station opens its detail route; return to the workspace before checking actions.
  await tester.pageBack();
  await tester.pumpAndSettle();

  await tester.tap(find.text('المزيد'));
  await tester.pumpAndSettle();
  addTearDown(api.close);
}

void main() {
  testWidgets(
    'station actions stay hidden when server returns no effective permissions',
    (tester) async {
      await _openMoreWithCapabilities(
        tester,
        capabilityResponse: http.Response(
          jsonEncode({
            'stationId': _stationId,
            'capabilities': {
              'observation.create': false,
              'observation.submit': false,
              'observation.review': false,
              'observation.approve': false,
              'observation.return_for_correction': false,
              'registrations.station.approve': false,
              'registrations.system.approve': false,
              'users.station.manage': false,
              'users.station.view': false,
              'stations.catalogue.review': false,
            },
            'source': 'server_authorization',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      expect(find.text('لا توجد وظائف رصد متاحة'), findsOneWidget);
      expect(find.text('مراجعة الرصدات'), findsNothing);
      expect(find.text('إدخال نشرة'), findsNothing);
      expect(find.text('مراجعة دليل المحطات'), findsNothing);
      expect(find.text('إدارة تعيينات المحطة'), findsNothing);
      expect(find.text('سجل تدقيق المحطة'), findsNothing);
    },
  );

  testWidgets(
    'network director sees only the station catalogue review action granted by server',
    (tester) async {
      await _openMoreWithCapabilities(
        tester,
        capabilityResponse: http.Response(
          jsonEncode({
            'stationId': _stationId,
            'capabilities': {
              'observation.create': false,
              'observation.submit': false,
              'observation.review': false,
              'observation.approve': false,
              'observation.return_for_correction': false,
              'registrations.station.approve': false,
              'registrations.system.approve': false,
              'users.station.manage': false,
              'users.station.view': false,
              'stations.catalogue.review': true,
            },
            'source': 'server_authorization',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      expect(find.text('مراجعة دليل المحطات'), findsOneWidget);
      expect(find.text('مراجعة الرصدات'), findsNothing);
      expect(find.text('إدخال نشرة'), findsNothing);
      expect(find.text('إدارة تعيينات المحطة'), findsNothing);
      expect(find.text('سجل تدقيق المحطة'), findsNothing);
    },
  );

  testWidgets(
    'station actions remain fail-closed when capability service is unavailable',
    (tester) async {
      await _openMoreWithCapabilities(
        tester,
        capabilityResponse: http.Response(
          jsonEncode({'error': 'capabilities_unavailable'}),
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      expect(find.text('الصلاحيات غير متاحة'), findsOneWidget);
      expect(find.text('مراجعة الرصدات'), findsNothing);
      expect(find.text('إدخال نشرة'), findsNothing);
      expect(find.text('مراجعة دليل المحطات'), findsNothing);
    },
  );

  testWidgets(
    'station head sees station-stage registration and scoped user management only',
    (tester) async {
      await _openMoreWithCapabilities(
        tester,
        capabilityResponse: http.Response(
          jsonEncode({
            'stationId': _stationId,
            'capabilities': {
              'observation.create': false,
              'observation.submit': false,
              'observation.review': false,
              'observation.approve': false,
              'observation.return_for_correction': false,
              'registrations.station.approve': true,
              'registrations.system.approve': false,
              'users.station.manage': true,
              'users.station.view': true,
              'stations.catalogue.review': false,
            },
            'source': 'server_authorization',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      expect(find.text('مراجعة طلبات التسجيل'), findsOneWidget);
      expect(find.text('إدارة تعيينات المحطة'), findsOneWidget);
      expect(find.text('سجل تدقيق المحطة'), findsOneWidget);
      expect(find.text('مراجعة دليل المحطات'), findsNothing);
      expect(find.text('مراجعة الرصدات'), findsNothing);
      expect(find.text('إدخال نشرة'), findsNothing);
    },
  );

  testWidgets(
    'system administrator sees only system-stage registration and scoped user management',
    (tester) async {
      await _openMoreWithCapabilities(
        tester,
        capabilityResponse: http.Response(
          jsonEncode({
            'stationId': _stationId,
            'capabilities': {
              'observation.create': false,
              'observation.submit': false,
              'observation.review': false,
              'observation.approve': false,
              'observation.return_for_correction': false,
              'registrations.station.approve': false,
              'registrations.system.approve': true,
              'users.station.manage': true,
              'users.station.view': true,
              'stations.catalogue.review': false,
            },
            'source': 'server_authorization',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );

      expect(find.text('مراجعة طلبات التسجيل'), findsOneWidget);
      expect(find.text('إدارة تعيينات المحطة'), findsOneWidget);
      expect(find.text('سجل تدقيق المحطة'), findsOneWidget);
      expect(find.text('مراجعة دليل المحطات'), findsNothing);
      expect(find.text('مراجعة الرصدات'), findsNothing);
      expect(find.text('إدخال نشرة'), findsNothing);
    },
  );

}
