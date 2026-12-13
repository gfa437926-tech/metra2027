import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/account/registration_request_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  http.Response jsonOk(Object body, {int status = 200}) => http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );

  testWidgets(
    'registration form selects a station from the server directory and submits its ID',
    (tester) async {
      Map<String, dynamic>? submitted;
      final api = MetraApiClient(
        baseUrl: 'https://api.example.test',
        accessTokenProvider: () async => 'access-token',
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/registration-roles') {
            return jsonOk([
              {'role_code': 'observer', 'name_ar': 'راصد'},
            ]);
          }
          if (request.url.path == '/api/v1/stations') {
            return jsonOk([
              {
                'id': stationId,
                'name_ar': 'محطة دمشق',
                'name_en': 'Damascus',
                'local_station_code': 'DAM-01',
                'station_type': 'automatic',
                'operational_status': 'active',
                'approval_status': 'approved',
                'is_demo': false,
              },
              {
                'id': '22222222-2222-4222-8222-222222222222',
                'name_ar': 'محطة تجريبية',
                'station_type': 'automatic',
                'operational_status': 'active',
                'approval_status': 'approved',
                'is_demo': true,
              },
              {
                'id': '33333333-3333-4333-8333-333333333333',
                'name_ar': 'محطة قيد الاعتماد',
                'station_type': 'classic',
                'operational_status': 'active',
                'approval_status': 'pending',
                'is_demo': false,
              },
            ]);
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/registration-requests') {
            submitted = jsonDecode(request.body) as Map<String, dynamic>;
            return jsonOk({'status': 'pending'}, status: 201);
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RegistrationRequestScreen(api: api)),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'أحمد');
      await tester.enterText(fields.at(1), 'محمد');
      await tester.enterText(fields.at(2), 'علي');
      await tester.enterText(fields.at(3), '12345678');

      final dropdowns = find.byType(DropdownButtonFormField<String>);
      expect(dropdowns, findsNWidgets(2));
      await tester.tap(dropdowns.first);
      await tester.pumpAndSettle();
      expect(find.text('محطة تجريبية'), findsNothing);
      expect(find.text('محطة قيد الاعتماد'), findsNothing);
      await tester.tap(find.text('محطة دمشق · DAM-01 · آلية').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      final submit = find.widgetWithText(FilledButton, 'إرسال طلب التسجيل');
      await tester.scrollUntilVisible(
        submit,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(submitted, isNotNull);
      expect(submitted!['stationId'], stationId);
      expect(submitted!['roleCode'], 'observer');
      expect(submitted!['termsVersion'], 'metra-terms-2026-11');
      expect(find.textContaining('تم استلام طلب التسجيل'), findsOneWidget);

      api.close();
    },
  );

  testWidgets(
    'registration status reloads when authenticated API client changes',
    (tester) async {
      MetraApiClient statusApi(String status) => MetraApiClient(
            baseUrl: 'https://api.example.test',
            accessTokenProvider: () async => 'access-token',
            client: MockClient((request) async {
              if (request.url.path == '/api/v1/account/registration-status') {
                return jsonOk({'status': status});
              }
              return http.Response('not found', 404);
            }),
          );

      final firstApi = statusApi('pending');
      final secondApi = statusApi('approved');
      Widget buildStatus(MetraApiClient api) => MaterialApp(
            home: Scaffold(body: RegistrationStatusScreen(api: api)),
          );

      await tester.pumpWidget(buildStatus(firstApi));
      await tester.pumpAndSettle();
      expect(find.text('بانتظار الموافقة'), findsOneWidget);

      await tester.pumpWidget(buildStatus(secondApi));
      await tester.pumpAndSettle();
      expect(find.text('معتمد'), findsOneWidget);
      expect(find.text('بانتظار الموافقة'), findsNothing);

      firstApi.close();
      secondApi.close();
    },
  );

  testWidgets(
    'registration submission stays disabled when the server returns no roles',
    (tester) async {
      final api = MetraApiClient(
        baseUrl: 'https://api.example.test',
        accessTokenProvider: () async => 'access-token',
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/registration-roles') {
            return jsonOk([]);
          }
          if (request.url.path == '/api/v1/stations') {
            return jsonOk([
              {
                'id': stationId,
                'name_ar': 'محطة دمشق',
                'station_type': 'automatic',
                'operational_status': 'active',
                'approval_status': 'approved',
                'is_demo': false,
              },
            ]);
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RegistrationRequestScreen(api: api)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا توجد أدوار تسجيل متاحة'), findsOneWidget);
      final submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إرسال طلب التسجيل'),
      );
      expect(submit.onPressed, isNull);
      api.close();
    },
  );

  testWidgets(
    'registration form fails closed when the station directory cannot load',
    (tester) async {
      final api = MetraApiClient(
        baseUrl: 'https://api.example.test',
        accessTokenProvider: () async => 'access-token',
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/registration-roles') {
            return jsonOk([
              {'role_code': 'observer', 'name_ar': 'راصد'},
            ]);
          }
          if (request.url.path == '/api/v1/stations') {
            return http.Response('forbidden', 403);
          }
          return http.Response('not found', 404);
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RegistrationRequestScreen(api: api)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تعذر تحميل دليل المحطات'), findsOneWidget);
      final submit = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إرسال طلب التسجيل'),
      );
      expect(submit.onPressed, isNull);
      expect(find.text('تعذر تحميل دليل المحطات'), findsOneWidget);

      api.close();
    },
  );
}
