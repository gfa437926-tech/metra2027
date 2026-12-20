import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';
import 'package:metra_mobile/core/drafts/observation_draft_store.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/notifications/local_notification_store.dart';
import 'package:metra_mobile/features/home/metra_home.dart';
import 'package:metra_mobile/features/stations/station_directory_screen.dart';
import 'package:metra_mobile/features/forecast_centres/forecast_centre_screen.dart';
import 'package:metra_mobile/core/widgets/metra_adaptive_navigation.dart';

void main() {
  testWidgets('local data stores follow the authenticated account identity', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    addTearDown(api.close);
    addTearDown(() {
      ObservationDraftStore.instance.setActiveAccountKey(null);
      LocalCatalogRecordStore.instance.setActiveAccountKey(null);
      LocalNotificationStore.instance.setActiveAccountKey(null);
    });

    await tester.pumpWidget(
      MaterialApp(home: MetraHome(api: api, userId: 'account-a')),
    );
    expect(ObservationDraftStore.instance.activeAccountKey, 'account-a');
    expect(LocalCatalogRecordStore.instance.activeAccountKey, 'account-a');
    expect(LocalNotificationStore.instance.activeAccountKey, 'account-a');

    await tester.pumpWidget(
      MaterialApp(home: MetraHome(api: api, userId: 'account-b')),
    );
    await tester.pump();
    expect(ObservationDraftStore.instance.activeAccountKey, 'account-b');
    expect(LocalCatalogRecordStore.instance.activeAccountKey, 'account-b');
    expect(LocalNotificationStore.instance.activeAccountKey, 'account-b');
  });

  testWidgets('configuration screen explains missing PostgreSQL auth configuration', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MetraConfigurationScreen()));
    expect(find.textContaining('إعداد تطبيق METRA 2027'), findsOneWidget);
    expect(find.textContaining('مزود مصادقة PostgreSQL البعيد غير مهيأ'), findsOneWidget);
    expect(find.textContaining('بيانات اعتماد قاعدة البيانات'), findsOneWidget);
  });

  testWidgets('station directory displays classic and automatic records together', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode([
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'local_station_code': 'CL-01',
          'name_ar': 'محطة كلاسيكية',
          'name_en': 'Classic station',
          'station_type': 'classic',
          'operational_status': 'unverified',
          'approval_status': 'pending',
          'is_demo': false,
          'elevation_m': 1150.0,
          'station_coordinates': [{'latitude': 24.7, 'longitude': 46.7, 'coordinate_source': 'surveyed', 'accuracy_m': 3.2}],
        },
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'local_station_code': 'AU-01',
          'name_ar': 'محطة آلية',
          'name_en': 'Automatic station',
          'station_type': 'automatic',
          'operational_status': 'active',
          'approval_status': 'approved',
          'is_demo': false,
          'station_coordinates': [{'latitude': 25.1, 'longitude': 47.1}],
        },
      ])), 200)),
    );
    String? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StationDirectoryScreen(
          api: api,
          onStationSelected: (id) => selected = id,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('القائمة'));
    await tester.pumpAndSettle();
    expect(find.text('محطة كلاسيكية'), findsOneWidget);
    expect(find.text('محطة آلية'), findsOneWidget);
    await tester.tap(find.byTooltip('تفاصيل المحطة').first);
    await tester.pumpAndSettle();
    expect(find.text('الارتفاع عن سطح البحر'), findsOneWidget);
    expect(find.text('1150.0 م'), findsOneWidget);
    expect(find.text('surveyed'), findsOneWidget);
    expect(find.textContaining('لا تمثل قياسات جوية لحظية'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق تفاصيل المحطة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محطة آلية'));
    expect(selected, '22222222-2222-4222-8222-222222222222');
    api.close();
  });
  testWidgets('local login remains locked until PostgreSQL server authorizes the account', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: null,
        localSetupStatusMessage: 'تهيئة خادم PostgreSQL غير جاهزة.',
      ),
    ));
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);
    expect(find.text('البريد الإلكتروني'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsNothing);
    expect(find.text('تهيئة خادم PostgreSQL غير جاهزة.'), findsOneWidget);
  });


  testWidgets('shared navigation adapts between compact and wide layouts', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const destinations = [
      NavigationDestination(icon: Icon(Icons.home_outlined), label: 'الرئيسية'),
      NavigationDestination(icon: Icon(Icons.map_outlined), label: 'المحطات'),
    ];

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MetraAdaptiveNavigation(
          selectedIndex: 0,
          destinations: destinations,
          onDestinationSelected: (_) {},
          child: const Center(child: Text('محتوى الصفحة')),
        ),
      ),
    ));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });


  testWidgets('forecast centre compares station catalogue metadata without inventing live readings', (tester) async {
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode([
        {
          'id': '11111111-1111-4111-8111-111111111111',
          'local_station_code': 'ST-01',
          'name_ar': 'محطة الساحل',
          'name_en': 'Coastal station',
          'station_type': 'synoptic',
          'operational_status': 'active',
          'approval_status': 'approved',
          'is_demo': false,
          'elevation_m': 25.0,
          'station_coordinates': [{'latitude': 35.5, 'longitude': 35.8, 'coordinate_source': 'surveyed', 'accuracy_m': 4.0}],
        },
        {
          'id': '22222222-2222-4222-8222-222222222222',
          'local_station_code': 'ST-02',
          'name_ar': 'محطة الجبل',
          'name_en': 'Mountain station',
          'station_type': 'classic',
          'operational_status': 'active',
          'approval_status': 'approved',
          'is_demo': false,
          'elevation_m': 1200.0,
          'station_coordinates': [{'latitude': 36.0, 'longitude': 36.2, 'coordinate_source': 'surveyed', 'accuracy_m': 5.0}],
        },
      ])), 200)),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ForecastCentreScreen(api: api)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('مقارنة المحطات'), findsOneWidget);
    expect(find.text('الرصدات اللحظية والنشرات غير متصلة'), findsOneWidget);
    final stationChoices = find.byType(CheckboxListTile);
    expect(stationChoices, findsNWidgets(2));
    await tester.ensureVisible(stationChoices.at(0));
    await tester.tap(stationChoices.at(0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(stationChoices.at(1));
    await tester.tap(stationChoices.at(1));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckboxListTile>(stationChoices.at(0)).value,
      isTrue,
    );
    expect(
      tester.widget<CheckboxListTile>(stationChoices.at(1)).value,
      isTrue,
    );
    expect(find.text('المقارنة الجغرافية'), findsOneWidget);
    expect(find.textContaining('لن نعرض قيماً افتراضية'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('1200.0 م'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('1200.0 م'), findsOneWidget);
    expect(find.text('المسافة من المرجع'), findsWidgets);
    api.close();
  });

}
