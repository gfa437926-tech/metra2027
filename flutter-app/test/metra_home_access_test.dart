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
          return _json([]);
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

    expect(find.text('الإدارة'), findsOneWidget);
    expect(find.text('العمليات'), findsNothing);
    expect(find.text('مراجعة طلبات التسجيل — المرحلة الأولى'), findsOneWidget);
    expect(find.text('إدارة تعيينات مستخدمي المحطة'), findsOneWidget);
    api.close();
  });
}
