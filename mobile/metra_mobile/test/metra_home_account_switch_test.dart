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
import 'package:metra_mobile/features/notifications/notifications_center_screen.dart';
import 'package:metra_mobile/features/reports/observation_reports_screen.dart';
import 'package:metra_mobile/features/settings/system_settings_screen.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  var elapsed = Duration.zero;
  const interval = Duration(milliseconds: 50);
  while (finder.evaluate().isEmpty && elapsed < timeout) {
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isNotEmpty) {
      await tester.drag(scrollables.last, const Offset(0, -250));
    }
    await tester.pump(interval);
    elapsed += interval;
  }
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
  }
  // The workspace contains indeterminate loading indicators while requests
  // are pending; the target finder is already awaited above, so settling every
  // animation can hang this helper indefinitely.
  await tester.pump();
  expect(finder, findsOneWidget);
}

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

  testWidgets('API client replacement clears the selected station context', (tester) async {
    final firstApi = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'first-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    final secondApi = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'second-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(firstApi.close);
    addTearDown(secondApi.close);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: firstApi, userId: 'account-a'),
    ));
    await tester.pump();
    final directory = tester.widget<StationDirectoryScreen>(
      find.byType(StationDirectoryScreen, skipOffstage: false),
    );
    directory.onStationSelected!(
      '11111111-1111-4111-8111-111111111111',
    );
    await tester.pump();

    await tester.tap(find.text('الرصد').last);
    await tester.pump();
    expect(find.textContaining('نماذج محلية'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: MetraHome(api: secondApi, userId: 'account-a'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Replacing the API client returns the workspace to the dashboard.
    expect(find.text('جودة الرصد تبدأ من بيانات موثوقة'), findsOneWidget);
    await tester.tap(find.text('نماذج الرصد'));
    await tester.pump();
    expect(
      find.textContaining('اختر محطة أولاً من دليل المحطات'),
      findsOneWidget,
    );
    expect(find.textContaining('تعذر تحديد الحساب النشط'), findsNothing);
  });

  testWidgets('account switch clears the previously selected station context',
      (tester) async {
    // Give the desktop navigation rail enough height for every destination.
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async => http.Response(
            request.url.queryParameters['offset'] == '0' ? jsonEncode([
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
            ]) : '[]',
            200,
            headers: {'content-type': 'application/json'},
          )),
    );
    addTearDown(api.close);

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
    expect(find.text('إدارة المحطة'), findsWidgets);
    expect(find.text('الإشعارات'), findsWidgets);
    await tester.tap(find.text('إدارة المحطة').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.textContaining('اختر محطة من دليل المحطات أولاً'),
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
    expect(find.byWidgetPredicate((widget) =>
      widget is NotificationsCenterScreen &&
      widget.key == const ValueKey('notifications:account-b'),
      skipOffstage: false), findsOneWidget);
    expect(find.byWidgetPredicate((widget) =>
      widget is ObservationReportsScreen &&
      widget.key == const ValueKey('reports:account-b'),
      skipOffstage: false), findsOneWidget);
    expect(find.byWidgetPredicate((widget) =>
      widget is SystemSettingsScreen &&
      widget.key == const ValueKey('settings:account-b'),
      skipOffstage: false), findsOneWidget);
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

  testWidgets('local account hub does not call Supabase password management',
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

    expect(find.text('إدارة كلمة مرور الدخول المحلي'), findsOneWidget);
    expect(find.textContaining('تُدار كلمة مرور الدخول المحلي من إعدادات الخادم المحلي الآمنة'), findsOneWidget);
    expect(find.text('تغيير كلمة المرور'), findsNothing);
  });



  testWidgets('padded auth subject cannot open local or server observation forms', (
    tester,
  ) async {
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

    final directory = tester.widget<StationDirectoryScreen>(
      find.byType(StationDirectoryScreen, skipOffstage: false),
    );
    directory.onStationSelected!(
      '11111111-1111-4111-8111-111111111111',
    );
    await tester.pump();

    await tester.tap(find.text('الرصد').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.textContaining('تعذر تحديد هوية الحساب؛ تم إيقاف النماذج والسجلات المحلية'),
      findsOneWidget,
    );

    await tester.tap(find.text('نماذج الإرسال'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.textContaining('تعذر تحديد الحساب النشط؛ أُوقفت نماذج الإرسال'),
      findsOneWidget,
    );
  });


  testWidgets('home dashboard exposes shortcuts and opens the complete module hub',
      (tester) async {
    // Keep the responsive dashboard inside the viewport so the shortcut tap
    // tests navigation rather than an off-screen hit target.
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    expect(find.text('الوصول السريع'), findsOneWidget);
    expect(find.text('دليل المحطات'), findsOneWidget);
    expect(find.text('نماذج الرصد'), findsOneWidget);
    expect(find.text('مركز الإشعارات'), findsOneWidget);
    expect(find.text('تقارير الرصد'), findsOneWidget);
    expect(find.text('جميع الواجهات والوحدات'), findsOneWidget);

    await tester.ensureVisible(find.text('جميع الواجهات والوحدات'));
    await tester.tap(find.text('جميع الواجهات والوحدات'));
    // Other IndexedStack pages may retain indeterminate loading indicators;
    // pump the route transition directly instead of waiting for global settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('مركز واجهات METRA القديم'), findsOneWidget);
    final moduleSearch = find.byKey(const ValueKey('legacy-module-search'));
    expect(moduleSearch, findsOneWidget);
    await tester.enterText(moduleSearch, 'مقارنة مراكز التنبؤ والمحطات');
    await tester.pump();
    expect(find.text('مقارنة مراكز التنبؤ والمحطات').last, findsOneWidget);
    expect(find.text('الوحدات المطابقة'), findsOneWidget);
    await tester.enterText(moduleSearch, 'مراجعة وصول السلطات');
    await tester.pump();
    expect(find.text('مراجعة وصول السلطات').last, findsOneWidget);
    await tester.enterText(moduleSearch, 'السجلات المحلية');
    await tester.pump();
    expect(find.text('السجلات المحلية').last, findsOneWidget);
  });


  testWidgets('settings account route preserves local authentication mode',
      (tester) async {
    final api = MetraApiClient(
      baseUrl: 'http://127.0.0.1:5000',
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
    await tester.tap(find.text('الإعدادات').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.ensureVisible(find.text('الحساب الشخصي وكلمة المرور'));
    await tester.tap(find.text('الحساب الشخصي وكلمة المرور'));
    await tester.pumpAndSettle();

    expect(find.text('إدارة كلمة مرور الدخول المحلي'), findsOneWidget);
    expect(
      find.textContaining('تُدار كلمة مرور الدخول المحلي من إعدادات الخادم المحلي الآمنة'),
      findsOneWidget,
    );
    expect(find.text('تغيير كلمة المرور'), findsNothing);
  });

}
