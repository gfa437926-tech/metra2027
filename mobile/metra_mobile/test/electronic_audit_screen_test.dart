import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/audit/electronic_audit_screen.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';

  testWidgets('electronic audit screen reads station audit through .NET and remains read-only',
      (tester) async {
    late http.Request captured;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'audit-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ElectronicAuditScreen(api: api, stationId: stationId),
      ),
    ));
    await tester.pumpAndSettle();

    expect(captured.url.path, '/api/v1/stations/$stationId/audit-log');
    expect(captured.headers['authorization'], 'Bearer audit-token');
    expect(find.text('التدقيق الإلكتروني'), findsOneWidget);
    expect(find.text('لا توجد أحداث ضمن النطاق'), findsOneWidget);
    expect(find.text('سجلات التدقيق (قراءة فقط)'), findsOneWidget);

    api.close();
  });

  testWidgets('electronic audit screen requires a selected station', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'audit-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ElectronicAuditScreen(api: api)),
    ));

    expect(find.textContaining('اختر محطة من دليل المحطات'), findsOneWidget);
    expect(find.text('لا توجد أحداث ضمن النطاق'), findsNothing);
    api.close();
  });
}
