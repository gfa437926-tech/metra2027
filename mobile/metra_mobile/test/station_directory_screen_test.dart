import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/stations/station_directory_screen.dart';

const _stations = [
  {
    'id': '123e4567-e89b-12d3-a456-426614174000',
    'name_ar': 'محطة دمشق',
    'name_en': 'Damascus Station',
    'local_station_code': 'DAM-01',
    'wmo_station_id': '40001',
    'station_type': 'classic',
    'operational_status': 'active',
    'approval_status': 'approved',
    'is_demo': false,
    'station_coordinates': [
      {
        'latitude': 33.5138,
        'longitude': 36.2765,
        'coordinate_source': 'approved_catalogue',
        'accuracy_m': 25,
      }
    ],
  },
  {
    'id': '223e4567-e89b-12d3-a456-426614174001',
    'name_ar': 'محطة حلب',
    'name_en': 'Aleppo Station',
    'local_station_code': 'ALP-02',
    'wmo_station_id': '40002',
    'station_type': 'automatic',
    'operational_status': 'active',
    'approval_status': 'approved',
    'is_demo': false,
    'station_coordinates': [],
  },
];

void main() {
  testWidgets('search filters the authorized directory by Arabic name and code',
      (tester) async {
    var requests = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
        requests++;
        expect(request.url.path, '/api/v1/stations');
        return http.Response(jsonEncode(_stations), 200);
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationDirectoryScreen(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('المحطات المعروضة: 2 من 2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.list_alt));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'حلب',
    );
    await tester.pumpAndSettle();

    expect(find.text('محطة حلب'), findsOneWidget);
    expect(find.text('محطة دمشق'), findsNothing);
    expect(find.text('المحطات المعروضة: 1 من 2'), findsOneWidget);
    expect(requests, 1, reason: 'Search must stay within the loaded authorized rows.');
  });

  testWidgets('search supports the WMO identifier and can be cleared',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response(jsonEncode(_stations), 200)),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationDirectoryScreen(
            api: api,
            onStationSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.list_alt));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '40001');
    await tester.pumpAndSettle();

    expect(find.text('محطة دمشق'), findsOneWidget);
    expect(find.text('محطة حلب'), findsNothing);

    await tester.tap(find.byKey(const Key('station-directory-clear-search')));
    await tester.pumpAndSettle();

    expect(find.text('محطة دمشق'), findsOneWidget);
    expect(find.text('محطة حلب'), findsOneWidget);
  });

  testWidgets('no-match search shows an explicit empty state and clear action',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response(jsonEncode(_stations), 200)),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StationDirectoryScreen(api: api)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'not-a-station');
    await tester.pumpAndSettle();

    expect(find.text('لا توجد نتائج مطابقة'), findsOneWidget);
    expect(find.text('مسح البحث'), findsOneWidget);
  });
}
