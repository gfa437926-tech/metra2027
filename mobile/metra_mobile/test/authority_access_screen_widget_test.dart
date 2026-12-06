import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/authorities/authority_access_screen.dart';

const authorityId = '11111111-1111-4111-8111-111111111111';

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
}
