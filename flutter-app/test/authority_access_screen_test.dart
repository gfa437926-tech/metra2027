import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/admin/authority_access_screen.dart';

void main() {

  testWidgets('authority access submits a self-membership request without granting locally',
      (tester) async {
    Map<String, dynamic>? membershipBody;
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add('${request.method} ${request.url.path} ${request.body}');
      if (request.url.path == '/api/v1/authorities') {
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {
              'id': '11111111-1111-4111-8111-111111111111',
              'authority_code': 'METRA-SY',
              'name_ar': 'الهيئة الوطنية',
              'name_en': 'National Meteorological Authority',
            },
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/capabilities')) {
        return http.Response(
          jsonEncode({
            'authorityId': '11111111-1111-4111-8111-111111111111',
            'capabilities': {
              'authority.access.review': false,
              'authority.access.revoke': false,
            },
            'source': 'server_authorization',
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/membership-roles')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {'role_code': 'observer', 'name_ar': 'راصد', 'is_requestable': true},
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/authorities/11111111-1111-4111-8111-111111111111/memberships') {
        membershipBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('{"id":"membership-request-1"}', 200);
      }
      if (request.url.path.endsWith('/access-audit') ||
          request.url.path.endsWith('/access-queue')) {
        return http.Response('[]', 200);
      }
      return http.Response('not_found', 404);
    });
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-access-token',
      client: client,
    );

    await tester.pumpWidget(MaterialApp(home: AuthorityAccessScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('طلب عضوية لنفسي'));
    await tester.pumpAndSettle();
    expect(find.text('طلب عضوية جهة'), findsOneWidget);
    expect(find.text('لا تملك صلاحية مراجعة طلبات هذه الجهة.'), findsNWidgets(2));
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'طلب انضمام للعمل في الجهة');
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();

    expect(requests.any((value) => value.contains('/memberships ')), isTrue, reason: requests.join('\n'));
    expect(membershipBody, isNotNull, reason: requests.join('\n'));
    expect(membershipBody, containsPair('userId', null));
    expect(membershipBody, containsPair('roleCode', 'observer'), reason: 'captured request: $membershipBody');
    expect(membershipBody?['reason'], 'طلب انضمام للعمل في الجهة');
    expect(membershipBody?['validFrom'], isA<String>());
    expect(find.text('أُرسل الطلب إلى الخادم للمراجعة.'), findsOneWidget);
    api.close();
  });

  testWidgets('authority access screen loads server catalogue, scoped queues and audit',
      (tester) async {
    final requested = <String>[];
    final client = MockClient((request) async {
      requested.add(request.url.path + (request.url.hasQuery ? '?${request.url.query}' : ''));
      if (request.url.path == '/api/v1/authorities') {
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {
              'id': '11111111-1111-4111-8111-111111111111',
              'authority_code': 'METRA-SY',
              'name_ar': 'الهيئة الوطنية للأرصاد',
              'name_en': 'National Meteorological Authority',
            },
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path.endsWith('/capabilities')) {
        return http.Response(
          jsonEncode({
            'authorityId': '11111111-1111-4111-8111-111111111111',
            'capabilities': {
              'authority.access.review': true,
              'authority.access.revoke': true,
            },
            'source': 'server_authorization',
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/access-audit')) {
        return http.Response('[]', 200);
      }
      if (request.url.path.endsWith('/access-queue')) {
        return http.Response('[]', 200);
      }
      return http.Response('not_found', 404);
    });
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-access-token',
      client: client,
    );

    await tester.pumpWidget(MaterialApp(
      home: AuthorityAccessScreen(api: api),
    ));
    await tester.pumpAndSettle();

    expect(find.text('إدارة العضويات والصلاحيات'), findsOneWidget);
    expect(find.text('الهيئة الوطنية للأرصاد'), findsOneWidget);
    expect(find.text('طلب عضوية لنفسي'), findsOneWidget);
    expect(find.text('طلب صلاحية'), findsOneWidget);
    expect(requested.any((path) => path.endsWith('/capabilities')), isTrue);
    expect(requested.any((path) => path.contains('kind=membership&limit=50')), isTrue);
    expect(requested.any((path) => path.contains('kind=permission_grant&limit=50')), isTrue);
    expect(requested.any((path) => path.endsWith('/access-audit?limit=100')), isTrue);

    await tester.tap(find.text('سجل التدقيق'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد أحداث تدقيق لهذه الجهة.'), findsOneWidget);
    api.close();
  });
}
