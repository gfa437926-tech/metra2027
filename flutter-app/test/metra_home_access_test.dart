import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/home/metra_home.dart';

http.Response _json(Object body) => http.Response(
      jsonEncode(body),
      200,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

MetraApiClient _api() => MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-context-test-token',
      client: MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/api/v1/stations') {
          return _json([
            {
              'id': 'station-1',
              'local_station_code': 'ST-01',
              'name_ar': 'محطة الاختبار',
              'name_en': 'Test station',
              'station_type': 'classic',
              'operational_status': 'active',
              'approval_status': 'approved',
              'is_demo': false,
              'station_coordinates': [
                {'latitude': 24.7, 'longitude': 46.7}
              ],
            },
          ]);
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/account/registration-status') {
          return _json({'account_state': 'active', 'registration_status': 'active'});
        }
        if (request.method == 'GET' && request.url.path == '/api/v1/authorities') {
          return _json([]);
        }
        return http.Response('not_found', 404);
      }),
    );

void main() {
  testWidgets('observer without seeded observation grants sees no operations or admin tabs',
      (tester) async {
    final api = _api();
    await tester.pumpWidget(MaterialApp(
      home: MetraHome(
        api: api,
        accessContext: {
          'account_state': 'active',
          'authority_scopes': [
            {'authority_id': 'authority-1', 'role_code': 'observer', 'permissions': []},
          ],
          'station_scopes': [
            {'station_id': 'station-1', 'authority_id': 'authority-1', 'role_code': 'observer', 'permissions': []},
          ],
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('المحطات'), findsOneWidget);
    expect(find.text('الحساب'), findsOneWidget);
    expect(find.text('العمليات'), findsNothing);
    expect(find.text('الإدارة'), findsNothing);
    expect(find.textContaining('مساحات الرصد غير مفعلة'), findsOneWidget);
    api.close();
  });

  testWidgets('station head sees only station administration backed by active grants',
      (tester) async {
    final api = _api();
    await tester.pumpWidget(MaterialApp(
      home: MetraHome(
        api: api,
        accessContext: {
          'account_state': 'active',
          'authority_scopes': [
            {'authority_id': 'authority-1', 'role_code': 'station_head', 'permissions': []},
          ],
          'station_scopes': [
            {
              'station_id': 'station-1',
              'authority_id': 'authority-1',
              'role_code': 'station_head',
              'permissions': [
                'registrations.station.approve',
                'users.station.view',
                'users.station.manage',
              ],
            },
          ],
        },
      ),
    ));
    await tester.pumpAndSettle();

    // Station-scoped administration must not open until the user selects one
    // of the server-returned stations inside their assignment scope.
    await tester.tap(find.text('المحطات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('القائمة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محطة الاختبار'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('الإدارة'));
    await tester.pumpAndSettle();

    expect(find.text('الإدارة'), findsOneWidget);
    expect(find.text('العمليات'), findsNothing);
    expect(find.text('مراجعة طلبات التسجيل — المرحلة الأولى'), findsOneWidget);
    expect(find.text('إدارة تعيينات مستخدمي المحطة'), findsOneWidget);
    api.close();
  });
}
