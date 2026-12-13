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
  expect(finder, findsOneWidget);
}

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
      if (request.method == 'GET' && request.url.path.endsWith('/api/v1/authorities')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {'id': authorityId, 'name_ar': 'سلطة ألف'},
            {'id': '33333333-3333-4333-8333-333333333333', 'name_ar': 'سلطة باء'},
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'GET' && request.url.path.endsWith('/access-queue')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {'id': '22222222-2222-4222-8222-222222222222', 'subject_label': 'طلب وصول'},
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' && request.url.path.endsWith('/decision')) {
        return decision.future;
      }
      return http.Response('{}', 200, headers: {'content-type': 'application/json'});
    }),
  );

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: AuthorityAccessScreen(api: client)),
  ));
  await tester.pumpAndSettle();
  // Closed DropdownButton renders its hint, not its menu items.
  await _pumpUntilFound(tester, find.byWidgetPredicate((widget) => widget is DropdownButton));

  await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
  await tester.pumpAndSettle();
  expect(find.text('سلطة ألف'), findsOneWidget);
  await tester.tap(find.text('سلطة ألف').last);
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextField), 'تم التحقق من المستندات');
  await tester.tap(find.text('اعتماد').last);
  await tester.pump();

  expect(requests.where((r) => r.method == 'POST').length, 1);

  await tester.tap(find.text('سلطة ألف'));
  await tester.pumpAndSettle();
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
      expect(request.url.path.endsWith('/api/v1/authorities'), isTrue);
      return http.Response(jsonEncode([
        {'id': authorityId, 'name_ar': authorityName},
      ]), 200, headers: {'content-type': 'application/json'});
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
    await _pumpUntilFound(
      tester,
      find.byWidgetPredicate((widget) => widget is DropdownButton),
    );
    await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
    await tester.pumpAndSettle();
    expect(find.text('سلطة قديمة'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuthorityAccessScreen(api: secondClient)),
    ));
    await tester.pumpAndSettle();
    await _pumpUntilFound(
      tester,
      find.byWidgetPredicate((widget) => widget is DropdownButton),
    );
    await tester.tap(find.byWidgetPredicate((widget) => widget is DropdownButton));
    await tester.pumpAndSettle();

    expect(find.text('سلطة محدثة'), findsOneWidget);
    expect(find.text('سلطة قديمة'), findsNothing);
    firstClient.close();
    secondClient.close();
  });

}
