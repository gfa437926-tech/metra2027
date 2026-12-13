import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/climatol/climatol_workspace_screen.dart';

Map<String, Object?> _station({
  required String id,
  required String name,
  required String code,
  bool demo = false,
  String approval = 'approved',
}) => {
      'id': id,
      'local_station_code': code,
      'name_ar': name,
      'name_en': name,
      'station_type': 'classic',
      'operational_status': 'active',
      'approval_status': approval,
      'is_demo': demo,
      'station_coordinates': <Object>[],
    };

Future<void> _scrollUntilFound(WidgetTester tester, Finder finder) async {
  final scrollables = find.descendant(
    of: find.byType(TabBarView),
    matching: find.byType(Scrollable),
  );
  final activeScrollables = scrollables.evaluate().where((element) {
    final state = (element as StatefulElement).state;
    return state is ScrollableState &&
        state.position.axisDirection == AxisDirection.down &&
        state.position.hasContentDimensions &&
        state.position.maxScrollExtent > 0;
  }).toList(growable: false);
  if (activeScrollables.isEmpty) {
    throw TestFailure('No scrollable CLIMATOL tab content was found.');
  }
  final scrollableFinder = find.byElementPredicate(
    (element) => identical(element, activeScrollables.first),
  );
  await tester.scrollUntilVisible(
    finder,
    260,
    scrollable: scrollableFinder,
  );
  await tester.ensureVisible(finder);
}


void main() {
  testWidgets(
    'CLIMATOL reference stations come only from approved production directory rows',
    (tester) async {
      const currentStationId = '11111111-1111-4111-8111-111111111111';
      const approvedReferenceId = '22222222-2222-4222-8222-222222222222';
      final api = MetraApiClient(
        baseUrl: 'https://api.example.test',
        accessTokenProvider: () async => 'test-token',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/v1/stations');
          expect(request.url.queryParameters['limit'], '500');
          return http.Response(
            jsonEncode([
              _station(
                id: currentStationId,
                name: 'المحطة الحالية',
                code: 'ST-CURRENT',
              ),
              _station(
                id: approvedReferenceId,
                name: 'محطة مرجعية معتمدة',
                code: 'ST-REF',
              ),
              _station(
                id: '33333333-3333-4333-8333-333333333333',
                name: 'محطة تجريبية',
                code: 'ST-DEMO',
                demo: true,
              ),
              _station(
                id: '44444444-4444-4444-8444-444444444444',
                name: 'محطة غير معتمدة',
                code: 'ST-PENDING',
                approval: 'pending',
              ),
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(api.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ClimatolWorkspaceScreen(
              stationId: currentStationId,
              api: api,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('عامل CLIMATOL الأولي موجود — غير مربوط بالتطبيق'), findsOneWidget);
      await _scrollUntilFound(
        tester,
        find.text('إرسال مهمة التجانس إلى المحرك'),
      );
      final engineButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'إرسال مهمة التجانس إلى المحرك'),
      );
      expect(engineButton.onPressed, isNull);

      await _scrollUntilFound(tester, find.text('محطة مرجعية معتمدة'));
      expect(find.text('محطة مرجعية معتمدة'), findsOneWidget);
      expect(find.text('المحطة الحالية'), findsNothing);
      expect(find.text('محطة تجريبية'), findsNothing);
      expect(find.text('محطة غير معتمدة'), findsNothing);

      await tester.ensureVisible(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pump();

      expect(find.text('مرجعية: $approvedReferenceId'), findsOneWidget);
    },
  );
}
