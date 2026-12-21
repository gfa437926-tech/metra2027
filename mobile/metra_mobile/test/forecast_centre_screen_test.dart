import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/forecast_centres/forecast_centre_screen.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  var elapsed = Duration.zero;
  const interval = Duration(milliseconds: 50);
  const timeout = Duration(seconds: 5);
  while (finder.evaluate().isEmpty && elapsed < timeout) {
    await tester.pump(interval);
    elapsed += interval;
  }
  expect(finder, findsOneWidget);
}

Map<String, Object?> _station({
  required String id,
  required String code,
  required String name,
  required double latitude,
  required double longitude,
}) => {
      'id': id,
      'local_station_code': code,
      'name_ar': name,
      'name_en': name,
      'station_type': 'classic',
      'operational_status': 'active',
      'approval_status': 'approved',
      'is_demo': false,
      'station_coordinates': [
        {'latitude': latitude, 'longitude': longitude}
      ],
    };

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    binding.window.physicalSizeTestValue = const Size(1440, 5000);
    binding.window.devicePixelRatioTestValue = 1;
  });
  tearDown(() {
    binding.window.clearPhysicalSizeTestValue();
    binding.window.clearDevicePixelRatioTestValue();
  });
  testWidgets('compares selected stations using their directory coordinates only',
      (tester) async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/stations');
      expect(request.url.queryParameters['limit'], '500');
      if (request.url.queryParameters['offset'] != '0') {
        return http.Response('[]', 200, headers: {'content-type': 'application/json'});
      }
      return http.Response(
        jsonEncode([
          _station(
            id: '11111111-1111-4111-8111-111111111111',
            code: 'ST-01',
            name: 'محطة المرجع',
            latitude: 0,
            longitude: 0,
          ),
          _station(
            id: '22222222-2222-4222-8222-222222222222',
            code: 'ST-02',
            name: 'محطة المقارنة',
            latitude: 0,
            longitude: 1,
          ),
        ]),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'}
      );
    });
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: client,
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ForecastCentreScreen(api: api)),
    ));
    await _pumpUntilFound(tester, find.text('محطة المرجع'));
    await _pumpUntilFound(tester, find.text('محطة المقارنة'));

    await tester.ensureVisible(find.text('محطة المرجع'));
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.ensureVisible(find.text('محطة المقارنة'));
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();

    // The comparison heading scrolls out of the lazy list viewport when
    // the result cards are brought into view. Assert the visible distance
    // first, then return to the top before checking the catalogue warning.
    expect(find.text('111.2 كم'), findsOneWidget);
    // ListView uses lazy children: an off-screen heading is not in the
    // element tree, so ensureVisible cannot discover it. Scroll back to the
    // start of the list before asserting the catalogue warning.
    await tester.drag(find.byType(ListView), const Offset(0, 1600));
    await tester.pump();
    expect(find.text('المقارنة الجغرافية'), findsOneWidget);
    expect(find.text('الرصدات اللحظية والنشرات غير متصلة'), findsOneWidget);
    expect(find.textContaining('لن نعرض قيماً افتراضية'), findsOneWidget);
  });

  testWidgets('does not calculate a distance when station coordinates are absent',
      (tester) async {
    final rows = [
      _station(
        id: '11111111-1111-4111-8111-111111111111',
        code: 'ST-01',
        name: 'محطة بإحداثيات',
        latitude: 0,
        longitude: 0,
      ),
      {
        'id': '22222222-2222-4222-8222-222222222222',
        'local_station_code': 'ST-02',
        'name_ar': 'محطة بلا إحداثيات',
        'name_en': 'Station without coordinates',
        'station_type': 'classic',
        'operational_status': 'active',
        'approval_status': 'approved',
        'is_demo': false,
        'station_coordinates': <Object>[],
      },
    ];
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async => http.Response(
        request.url.queryParameters['offset'] == '0' ? jsonEncode(rows) : '[]',
        200,
        headers: {'content-type': 'application/json; charset=utf-8'}
      )),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ForecastCentreScreen(api: api)),
    ));
    // Wait for the asynchronous station-directory request before attempting
    // to scroll to lazily built station rows.
    await _pumpUntilFound(tester, find.text('محطة بإحداثيات'));
    await _pumpUntilFound(tester, find.text('محطة بلا إحداثيات'));

    await tester.ensureVisible(find.text('محطة بإحداثيات'));
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.ensureVisible(find.text('محطة بلا إحداثيات'));
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();

    expect(find.textContaining('غير قابلة للحساب'), findsOneWidget);
  });
  testWidgets('clears a previous comparison when the station directory is refreshed',
      (tester) async {
    var requestCount = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
        if (request.url.queryParameters['offset'] != '0') {
          return http.Response('[]', 200);
        }
        requestCount++;
        final rows = requestCount == 1
            ? [
                _station(
                  id: '11111111-1111-4111-8111-111111111111',
                  code: 'ST-01',
                  name: 'محطة أولى',
                  latitude: 0,
                  longitude: 0,
                ),
                _station(
                  id: '22222222-2222-4222-8222-222222222222',
                  code: 'ST-02',
                  name: 'محطة ثانية',
                  latitude: 0,
                  longitude: 1,
                ),
              ]
            : [
                _station(
                  id: '11111111-1111-4111-8111-111111111111',
                  code: 'ST-01',
                  name: 'محطة أولى',
                  latitude: 0,
                  longitude: 0,
                ),
              ];
        return http.Response(
          jsonEncode(rows),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'}
        );
      }),
    );
    addTearDown(api.close);

    // Assert the mocked API payload is accepted before exercising the widget.
    // This keeps a malformed fixture distinct from a rendering/reload failure.
    final initialDirectory = await api.getAllStationDirectory();
    expect(initialDirectory.map((station) => station.nameArabic),
        containsAll(['محطة أولى', 'محطة ثانية']));
    requestCount = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ForecastCentreScreen(api: api)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // The list is populated asynchronously; assert both rows exist before
    // interacting with the lazy ListView.
    await _pumpUntilFound(tester, find.text('محطة أولى'));
    await _pumpUntilFound(tester, find.text('محطة ثانية'));

    await tester.ensureVisible(find.text('محطة أولى'));
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.ensureVisible(find.text('محطة ثانية'));
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    await tester.ensureVisible(find.text('المقارنة الجغرافية'));
    await tester.pump();
    expect(find.text('المقارنة الجغرافية'), findsOneWidget);

    await tester.ensureVisible(find.text('تحديث الدليل'));
    await tester.tap(find.text('تحديث الدليل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(requestCount, 2);
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();
    expect(find.text('اختر محطتين على الأقل'), findsOneWidget);
    expect(find.text('المقارنة الجغرافية'), findsNothing);
  });

}
