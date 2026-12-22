import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/admin/user_management_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  testWidgets('restored user management screen exposes station, registration and authority workspaces',
      (tester) async {
    final requestedPaths = <String>[];
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'user-management-token',
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/api/v1/authorities' ||
            request.url.path == '/api/v1/registration-roles' ||
            request.url.path == '/api/v1/stations/$stationId/users') {
          return http.Response('[]', 200);
        }
        if (request.url.path == '/api/v1/account/registration-status') {
          return http.Response(jsonEncode({'status': 'not_registered'}), 200);
        }
        return http.Response('[]', 200);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: UserManagementScreen(api: api, stationId: stationId),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('إدارة الحسابات والمستخدمين'), findsOneWidget);
    expect(find.text('مستخدمو المحطة'), findsOneWidget);
    expect(find.text('التسجيل'), findsOneWidget);
    expect(find.text('الجهة والصلاحيات'), findsOneWidget);
    expect(find.text('سجل الوصول'), findsOneWidget);
    expect(requestedPaths, contains('/api/v1/authorities'));
    expect(requestedPaths, contains('/api/v1/registration-roles'));
    expect(requestedPaths, contains('/api/v1/account/registration-status'));
    expect(requestedPaths, contains('/api/v1/stations/$stationId/users'));

    api.close();
  });
}
