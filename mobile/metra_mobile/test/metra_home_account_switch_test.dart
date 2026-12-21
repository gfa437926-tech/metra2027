import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/home/metra_home.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/notifications/local_notification_store.dart';
import 'package:metra_mobile/features/stations/station_directory_screen.dart';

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
  testWidgets('padded auth subject is not normalized into a local account scope',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: api, userId: ' account-a '),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(ObservationDraftStore.instance.activeAccountKey, isNull);
    expect(LocalCatalogRecordStore.instance.activeAccountKey, isNull);
    expect(LocalNotificationStore.instance.activeAccountKey, isNull);
  });

  testWidgets('disposing the signed-in workspace clears the active account scope',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: api, userId: 'account-a'),
    ));
    await tester.pump();
    expect(ObservationDraftStore.instance.activeAccountKey, 'account-a');
    expect(LocalCatalogRecordStore.instance.activeAccountKey, 'account-a');
    expect(LocalNotificationStore.instance.activeAccountKey, 'account-a');

    // Replacing the authenticated workspace simulates sign-out to the login
    // tree. Account-owned records remain stored but are no longer the active
    // visible namespace while no user is signed in.
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Text('تسجيل الدخول')),
    ));
    await tester.pump();

    expect(ObservationDraftStore.instance.activeAccountKey, isNull);
    expect(LocalCatalogRecordStore.instance.activeAccountKey, isNull);
    expect(LocalNotificationStore.instance.activeAccountKey, isNull);
  });

  testWidgets('account switch clears the previously selected station context',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
            if (request.url.path != '/api/v1/stations') {
              return http.Response('[]', 200);
            }
            if (request.url.queryParameters['offset'] != '0') {
              return http.Response('[]', 200);
            }
            return _jsonResponse([
              {
                'id': '11111111-1111-4111-8111-111111111111',
                'local_station_code': 'ST-01',
                'name_ar': 'محطة الاختبار',
                'name_en': 'Test station',
                'station_type': 'classic',
                'operational_status': 'active',
                'approval_status': 'approved',
                'is_demo': false,
                'station_coordinates': [
                  {'latitude': 35.0, 'longitude': 36.0}
                ],
              }
            ]);
          }),
    );
    addTearDown(api.close);
    expect(api.isConfigured, isTrue);
    final stationProbe = await tester.runAsync(api.getAllStationDirectory);
    expect(stationProbe, isNotNull);
    expect(stationProbe!, hasLength(1));
    expect(stationProbe.single.nameArabic, 'محطة الاختبار');

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: api, userId: 'account-a'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byWidgetPredicate((widget) =>
      widget is StationDirectoryScreen &&
      widget.key == const ValueKey('station-directory:account-a'),
      skipOffstage: false),
      findsOneWidget);
    expect(find.text('إدارة المحطة'), findsNWidgets(2));
    expect(find.text('الإشعارات'), findsNWidgets(2));
    await tester.ensureVisible(find.text('إدارة المحطة').last);
    // The IndexedStack intentionally retains background pages. Some keep
    // progress animations alive, so pump a bounded frame instead of settling
    // every offstage animation in the entire application.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('إدارة المحطة').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('اختر محطة من دليل المحطات أولاً لعرض أدوات الإدارة'),
      findsOneWidget,
    );

    await tester.tap(find.text('المحطات').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Switch the station directory from map to list through the segment's
    // stable icon, not its localized label (which can be outside the hit area
    // in compact navigation layouts).
    await tester.ensureVisible(find.byIcon(Icons.list_alt));
    await tester.tap(find.byIcon(Icons.list_alt));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _pumpUntilFound(tester, find.text('محطة الاختبار'));
    await tester.tap(find.text('محطة الاختبار'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('الرصد').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('نماذج محلية'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: api, userId: 'account-b'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byWidgetPredicate((widget) =>
      widget is StationDirectoryScreen &&
      widget.key == const ValueKey('station-directory:account-b'),
      skipOffstage: false),
      findsOneWidget);
    await tester.tap(find.text('الرصد').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.textContaining('اختر محطة أولاً من دليل المحطات'),
      findsOneWidget,
    );
  });
  testWidgets('opens the account hub from the workspace app bar',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(
        api: api,
        userId: 'account-a',
        userEmail: 'operator@example.test',
      ),
    ));
    await tester.pump();

    await tester.tap(find.byTooltip('الحساب الشخصي'));
    await tester.pumpAndSettle();

    expect(find.text('operator@example.test'), findsOneWidget);
    expect(find.text('طلب تسجيل على محطة'), findsOneWidget);
    expect(find.text('حالة طلب التسجيل'), findsOneWidget);
    await tester.ensureVisible(find.text('تغيير كلمة المرور'));
    expect(find.text('تغيير كلمة المرور'), findsOneWidget);
  });

  testWidgets('local account hub explains server-managed password without exposing fields',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(
        api: api,
        userId: 'local-account',
        localAuthMode: true,
      ),
    ));
    await tester.tap(find.byTooltip('الحساب الشخصي'));
    await tester.pumpAndSettle();

    expect(find.text('تغيير كلمة المرور'), findsOneWidget);
    expect(
      find.textContaining('تُدار كلمة مرور الدخول المحلي من إعدادات الخادم الآمنة'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text('تحديث كلمة المرور'), findsNothing);
  });



  testWidgets('padded auth subject cannot open local or server observation forms', (
    tester,
  ) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async => _jsonResponse(
        request.url.queryParameters['offset'] == '0' ? [
          {
            'id': '11111111-1111-4111-8111-111111111111',
            'local_station_code': 'ST-01',
            'name_ar': 'محطة الاختبار',
            'name_en': 'Test station',
            'station_type': 'classic',
            'operational_status': 'active',
            'approval_status': 'approved',
            'is_demo': false,
            'station_coordinates': [
              {'latitude': 35.0, 'longitude': 36.0}
            ],
          }
        ] : [],
      )),
    );
    addTearDown(api.close);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: api, userId: ' account-a '),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('المحطات').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.byIcon(Icons.list_alt));
    await tester.tap(find.byIcon(Icons.list_alt));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _pumpUntilFound(tester, find.text('محطة الاختبار'));
    await tester.tap(find.text('محطة الاختبار'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('الرصد').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('تعذر تحديد هوية الحساب؛ تم إيقاف النماذج والسجلات المحلية'),
      findsOneWidget,
    );

    await tester.tap(find.text('نماذج الإرسال'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.textContaining('تعذر تحديد الحساب النشط؛ أُوقفت نماذج الإرسال'),
      findsOneWidget,
    );
  });

}
