import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/forecast_centres/forecast_centre_screen.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
  } else {
    final verticalScrollables = tester
        .widgetList<Scrollable>(find.byType(Scrollable))
        .where((scrollable) => scrollable.axisDirection == AxisDirection.down)
        .toList(growable: false);
    if (verticalScrollables.isEmpty) {
      throw TestFailure(
        'Target was not built and the screen has no vertical scrollable: $finder',
      );
    }
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ).last,
    );
  }
  await tester.pumpAndSettle();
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
        headers: {'content-type': 'application/json'},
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('محطة المرجع'), findsOneWidget);
    expect(find.text('محطة المقارنة'), findsOneWidget);
    expect(find.text('الرصدات اللحظية والنشرات غير متصلة'), findsOneWidget);
    expect(find.textContaining('لن نعرض قيماً افتراضية'), findsOneWidget);

    await tester.ensureVisible(find.text('محطة المرجع'));
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.ensureVisible(find.text('محطة المقارنة'));
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();

    // The computed distance is based only on the station-directory coordinates.
    expect(find.text('111.2 كم'), findsOneWidget);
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
        headers: {'content-type': 'application/json'},
      )),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ForecastCentreScreen(api: api)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Wait for the asynchronous station-directory request before attempting
    // to scroll to lazily built station rows.
    expect(find.text('محطة بإحداثيات'), findsOneWidget);
    expect(find.text('محطة بلا إحداثيات'), findsOneWidget);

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
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(api.close);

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
    await _pumpUntilFound(tester, find.text('المقارنة الجغرافية'));
    expect(find.text('المقارنة الجغرافية'), findsOneWidget);

    // The refresh action is above the comparison cards and may have been
    // disposed by ListView's lazy child builder while scrolling down.
    await tester.drag(find.byType(ListView), const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.text('تحديث الدليل'), findsOneWidget);
    await tester.tap(find.text('تحديث الدليل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(requestCount, 2);
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();
    expect(find.text('اختر محطتين على الأقل'), findsOneWidget);
    expect(find.text('المقارنة الجغرافية'), findsNothing);
  });


  testWidgets('replacing API client clears selected forecast-centre comparison', (tester) async {
    http.Client makeClient(String prefix) => MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/stations');
      if (request.url.queryParameters['offset'] != '0') {
        return http.Response('[]', 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response(
        jsonEncode([
          _station(
            id: '11111111-1111-4111-8111-111111111111',
            code: '${prefix}01',
            name: '${prefix} محطة أولى',
            latitude: 0,
            longitude: 0,
          ),
          _station(
            id: '22222222-2222-4222-8222-222222222222',
            code: '${prefix}02',
            name: '${prefix} محطة ثانية',
            latitude: 0,
            longitude: 1,
          ),
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final firstApi = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'first-token',
      client: makeClient('قديمة'),
    );
    final secondApi = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'second-token',
      client: makeClient('محدثة'),
    );
    addTearDown(firstApi.close);
    addTearDown(secondApi.close);

    Widget screen(MetraApiClient api) => MaterialApp(
          home: Scaffold(body: ForecastCentreScreen(api: api)),
        );

    await tester.pumpWidget(screen(firstApi));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _pumpUntilFound(tester, find.text('قديمة محطة أولى'));
    await _pumpUntilFound(tester, find.text('قديمة محطة ثانية'));

    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    expect(find.text('المقارنة الجغرافية'), findsOneWidget);

    await tester.pumpWidget(screen(secondApi));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await _pumpUntilFound(tester, find.text('محدثة محطة أولى'));
    await _pumpUntilFound(tester, find.text('محدثة محطة ثانية'));

    expect(find.text('المقارنة الجغرافية'), findsNothing);
    expect(find.text('اختر محطتين على الأقل'), findsOneWidget);
  });

}
