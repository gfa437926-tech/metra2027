import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/reports/metra_reports_workspace_screen.dart';

void main() {
  testWidgets('reports hub opens the station archive and requires a station first',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'reports-token',
      client: MockClient((_) async => http.Response('{}', 200)),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MetraReportsWorkspaceScreen(api: api, stationId: null),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مركز التقارير'), findsOneWidget);
    expect(find.text('التقارير المحلية'), findsOneWidget);
    expect(find.text('أرشيف الرصدات المعتمدة'), findsOneWidget);

    await tester.tap(find.text('فتح الأرشيف'));
    await tester.pumpAndSettle();

    expect(find.text('اختر محطة أولاً'), findsOneWidget);
    expect(find.textContaining('افتح دليل المحطات'), findsOneWidget);
    api.close();
  });
}
