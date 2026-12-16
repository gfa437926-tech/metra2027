import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/authorities/authority_access_screen.dart';

void main() {
  test('authority load errors distinguish unauthenticated and forbidden', () {
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(401, 'request_failed'),
        'تعذر التحميل',
      ),
      'يلزم تسجيل الدخول',
    );
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(403, 'request_failed'),
        'تعذر التحميل',
      ),
      'غير مصرح بهذا الإجراء',
    );
  });

  test('authority load errors preserve fallback for other failures', () {
    expect(
      authorityLoadErrorTitle(
        const MetraApiException(500, 'request_failed'),
        'تعذر التحميل',
      ),
      'تعذر التحميل',
    );
    expect(
      authorityLoadErrorTitle(null, 'تعذر التحميل'),
      'تعذر التحميل',
    );
  });

  testWidgets('renders authority catalogue returned by the API', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/authorities');
        expect(request.headers['authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode([
            {'id': 'authority-1', 'name_ar': 'السلطة المركزية', 'code': 'CENTRAL'},
            {'id': 'authority-2', 'name_ar': 'سلطة المنطقة', 'code': 'REGION'},
          ]),
          200,
        );
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: AuthorityAccessScreen(api: api),
    ));
    await tester.pumpAndSettle();

    expect(find.text('السلطات والصلاحيات'), findsOneWidget);
    expect(find.text('السلطة المركزية'), findsOneWidget);
    expect(find.text('السلطة المنطقة'), findsOneWidget);
    expect(find.text('CENTRAL'), findsOneWidget);
    api.close();
  });

  testWidgets('shows an explicit empty state for an empty catalogue', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );

    await tester.pumpWidget(MaterialApp(
      home: AuthorityAccessScreen(api: api),
    ));
    await tester.pumpAndSettle();

    expect(find.text('لا توجد سلطات متاحة لحسابك.'), findsOneWidget);
    api.close();
  });

  testWidgets('shows forbidden state and retries catalogue loading', (tester) async {
    var requests = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async {
        requests++;
        if (requests == 1) return http.Response('{"error":"forbidden"}', 403);
        return http.Response(
          jsonEncode([{'id': 'authority-1', 'name_ar': 'السلطة المركزية'}]),
          200,
        );
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: AuthorityAccessScreen(api: api),
    ));
    await tester.pumpAndSettle();

    expect(find.text('غير مصرح بهذا الإجراء'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(requests, 2);
    expect(find.text('السلطة المركزية'), findsOneWidget);
    api.close();
  });
}
