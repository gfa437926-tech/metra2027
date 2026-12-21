import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/authorities/authority_access_screen.dart';

const authorityId = '11111111-1111-4111-8111-111111111111';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  var elapsed = Duration.zero;
  const interval = Duration(milliseconds: 50);
  while (finder.evaluate().isEmpty && elapsed < timeout) {
    await tester.pump(interval);
    elapsed += interval;
  }
  if (finder.evaluate().isEmpty) {
    final visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .where((value) => value.trim().isNotEmpty)
        .toList(growable: false);
    throw TestFailure(
      'Expected widget was not found: $finder. Visible text: $visibleText',
    );
  }
  expect(finder, findsOneWidget);
}

http.Response _jsonResponse(Object? value, {int statusCode = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(value)),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  testWidgets('authority catalogue 403 is shown as a server authorization denial', (tester) async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'observer-token',
      client: MockClient((request) async {
        expect(request.url.path, '/api/v1/authorities');
        return http.Response(jsonEncode({'error': 'forbidden'}), 403);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthorityAccessScreen(api: client)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('غير مصرح بهذا الإجراء'), findsOneWidget);
    expect(find.text('اعتماد'), findsNothing);
    expect(find.text('رفض'), findsNothing);
    client.close();
  });

  testWidgets('authority catalogue 401 asks the user to authenticate', (tester) async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'expired-token',
      client: MockClient((request) async =>
          http.Response(jsonEncode({'error': 'unauthorized'}), 401)),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthorityAccessScreen(api: client)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('يلزم تسجيل الدخول'), findsOneWidget);
    expect(find.text('اعتماد'), findsNothing);
    client.close();
  });

  testWidgets('late authority decision cannot replace the newly selected authority queue', (tester) async {
  final decision = Completer<http.Response>();
  final requests = <http.Request>[];
  final client = MetraApiClient(
    baseUrl: 'https://api.example.test',
    accessTokenProvider: () async => 'reviewer-token',
    client: MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == '/api/v1/authorities') {
        return _jsonResponse([
          {'id': authorityId, 'name_ar': 'سلطة ألف'},
          {'id': '33333333-3333-4333-8333-333333333333', 'name_ar': 'سلطة باء'},
        ]);
      }
      if (request.method == 'GET' && request.url.path.endsWith('/membership-roles')) {
        return _jsonResponse([
          {
            'role_code': 'member_observer',
            'name_ar': 'عضو راصد',
            'is_requestable': true,
          },
        ]);
      }
      if (request.method == 'GET' && request.url.path.endsWith('/permission-options')) {
        return _jsonResponse([
          {'permission_code': 'observations.review'},
        ]);
      }
      if (request.method == 'GET' && request.url.path.endsWith('/access-queue')) {
        return _jsonResponse([
          {'id': '22222222-2222-4222-8222-222222222222', 'subject_label': 'طلب وصول'},
        ]);
      }
      if (request.method == 'POST' && request.url.path.endsWith('/decision')) {
        return decision.future;
      }
      return http.Response('{}', 200);
    }),
  );

  expect(client.isConfigured, isTrue);
  final authorityProbe = await tester.runAsync(client.getAuthorities);
  expect(authorityProbe, isNotNull);
  expect(authorityProbe!, hasLength(2));

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: AuthorityAccessScreen(api: client)),
  ));
  await tester.pumpAndSettle();
  // Wait for the loaded authority selector itself; the DropdownButton hint
  // is not a stable finder across Flutter Material rendering versions.
  await _pumpUntilFound(tester, find.byWidgetPredicate((widget) => widget is DropdownButton));

  await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
  await tester.pumpAndSettle();
  await tester.tap(find.text('سلطة ألف').last);
  await tester.pumpAndSettle();

  await tester.scrollUntilVisible(
    find.byKey(const Key('authority-decision-reason')),
    280,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(
    find.byKey(const Key('authority-decision-reason')),
    'تم التحقق من المستندات',
  );
  await tester.scrollUntilVisible(
    find.text('اعتماد').last,
    280,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text('اعتماد').last);
  await tester.pump();

  expect(requests.where((r) => r.method == 'POST').length, 1);

  await tester.scrollUntilVisible(
    find.byKey(const Key('authority-selector')),
    -280,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(find.byKey(const Key('authority-selector')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('authority-selector')));
  await tester.pumpAndSettle();
  await _pumpUntilFound(tester, find.text('سلطة باء'));
  await tester.ensureVisible(find.text('سلطة باء').last);
  await tester.tap(find.text('سلطة باء').last);
  await tester.pumpAndSettle();

  decision.complete(http.Response('{}', 200));
  await tester.pumpAndSettle();

  final queueReads = requests.where(
    (r) => r.method == 'GET' && r.url.path.endsWith('/access-queue'),
  ).toList();
  expect(queueReads.length, 2);
  expect(queueReads.last.url.path, contains('33333333-3333-4333-8333-333333333333'));
  expect(find.text('تم إرسال قرار الاعتماد إلى الخادم.'), findsNothing);
  client.close();
});

  testWidgets('replacing API client reloads authority catalogue and clears selection', (tester) async {
    http.Client makeClient(String authorityName) => MockClient((request) async {
      expect(request.url.path, '/api/v1/authorities');
      return _jsonResponse([
        {'id': authorityId, 'name_ar': authorityName},
      ]);
    });

    final firstClient = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'reviewer-token',
      client: makeClient('سلطة قديمة'),
    );
    final secondClient = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'reviewer-token',
      client: makeClient('سلطة محدثة'),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthorityAccessScreen(api: firstClient)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
    await tester.pumpAndSettle();
    expect(find.text('سلطة قديمة'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthorityAccessScreen(api: secondClient)),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
    await tester.pumpAndSettle();

    expect(find.text('سلطة محدثة'), findsOneWidget);
    expect(find.text('سلطة قديمة'), findsNothing);
    firstClient.close();
    secondClient.close();
  });

  testWidgets(
    'authority screen submits membership and permission requests and revokes active membership',
    (tester) async {
      final requests = <http.Request>[];
      final client = MetraApiClient(
        baseUrl: 'https://api.example.test',
        accessTokenProvider: () async => 'authority-token',
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET' && request.url.path == '/api/v1/authorities') {
            return _jsonResponse([
              {
                'id': authorityId,
                'authority_code': 'AUTH-1',
                'name_ar': 'سلطة ألف',
              },
            ]);
          }
          if (request.method == 'GET' && request.url.path.endsWith('/membership-roles')) {
            return _jsonResponse([
              {
                'role_code': 'member_observer',
                'name_ar': 'عضو راصد',
                'is_requestable': true,
              },
              {
                'role_code': 'system_admin',
                'name_ar': 'مدير نظام',
                'is_requestable': false,
              },
            ]);
          }
          if (request.method == 'GET' && request.url.path.endsWith('/permission-options')) {
            return _jsonResponse([
              {'permission_code': 'observations.review'},
            ]);
          }
          if (request.method == 'GET' && request.url.path.endsWith('/access-queue')) {
            if (request.url.queryParameters['kind'] == 'membership_active') {
              return _jsonResponse([
                {
                  'id': '22222222-2222-4222-8222-222222222222',
                  'subject_label': 'عضو فعّال',
                  'role_code': 'member_observer',
                },
              ]);
            }
            return _jsonResponse([]);
          }
          if (request.method == 'POST') return _jsonResponse({});
          return _jsonResponse([]);
        }),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AuthorityAccessScreen(api: client)),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('authority-selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سلطة ألف (AUTH-1)').last);
      await tester.pumpAndSettle();

      await _pumpUntilFound(
        tester,
        find.byKey(const Key('authority-membership-role')),
      );
      expect(find.text('مدير نظام'), findsNothing);
      await tester.tap(find.byKey(const Key('authority-membership-role')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('عضو راصد').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('authority-membership-reason')),
        'أعمل ضمن فريق الرصد العلمي',
      );
      await tester.ensureVisible(find.byKey(const Key('authority-request-membership')));
      await tester.tap(find.byKey(const Key('authority-request-membership')));
      await tester.pumpAndSettle();
      expect(find.text('أُرسل طلب العضوية إلى الخادم للمراجعة.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('authority-permission-option')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('observations.review').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('authority-permission-reason')),
        'أحتاج مراجعة النشرات المعتمدة',
      );
      await tester.ensureVisible(find.byKey(const Key('authority-request-permission')));
      await tester.tap(find.byKey(const Key('authority-request-permission')));
      await tester.pumpAndSettle();
      expect(find.text('أُرسل طلب منح الصلاحية إلى الخادم للمراجعة.'), findsOneWidget);

      final membershipRequest = requests.firstWhere(
        (request) => request.method == 'POST' &&
            request.url.path.endsWith('/memberships'),
      );
      final membershipBody =
          jsonDecode(membershipRequest.body) as Map<String, dynamic>;
      expect(membershipBody['roleCode'], 'member_observer');
      expect(membershipBody['userId'], isNull);
      expect(membershipBody['reason'], 'أعمل ضمن فريق الرصد العلمي');

      final permissionRequest = requests.firstWhere(
        (request) => request.method == 'POST' &&
            request.url.path.endsWith('/permission-grants'),
      );
      final permissionBody =
          jsonDecode(permissionRequest.body) as Map<String, dynamic>;
      expect(permissionBody['permissionCode'], 'observations.review');
      expect(permissionBody['reason'], 'أحتاج مراجعة النشرات المعتمدة');

      await tester.scrollUntilVisible(
        find.byKey(const Key('authority-kind-membership_active')),
        -280,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('authority-kind-membership_active')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('authority-kind-membership_active')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChoiceChip>(
          find.byKey(const Key('authority-kind-membership_active')),
        ).selected,
        isTrue,
      );
      expect(
        requests
            .where((request) => request.method == 'GET' &&
                request.url.path.endsWith('/access-queue'))
            .map((request) => request.url.queryParameters['kind']),
        contains('membership_active'),
      );
      await tester.scrollUntilVisible(
        find.text('عضو فعّال'),
        280,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('عضو فعّال'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('authority-revocation-reason')),
        'انتهت الحاجة التشغيلية للعضوية',
      );
      await tester.ensureVisible(find.byKey(const Key('authority-revoke-active')));
      await tester.tap(find.byKey(const Key('authority-revoke-active')));
      await tester.pumpAndSettle();

      expect(
        requests.any((request) =>
            request.method == 'POST' &&
            request.url.path.endsWith(
              '/memberships/22222222-2222-4222-8222-222222222222/revocation',
            )),
        isTrue,
      );
      client.close();
    },
  );

}
