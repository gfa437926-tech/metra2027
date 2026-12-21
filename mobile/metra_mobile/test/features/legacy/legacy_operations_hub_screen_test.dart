import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/legacy/legacy_operations_hub_screen.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    binding.window.physicalSizeTestValue = const Size(1440, 5000);
    binding.window.devicePixelRatioTestValue = 1;
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    LocalCatalogRecordStore.resetForTesting();
    LocalCatalogRecordStore.instance.setActiveAccountKey('legacy-hub-test-account');
  });
  tearDown(() {
    binding.window.clearPhysicalSizeTestValue();
    binding.window.clearDevicePixelRatioTestValue();
  });

  testWidgets('lists all inventoried legacy manager and reporting workspaces',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LegacyOperationsHubScreen()),
      ),
    );

    expect(find.text('مركز واجهات METRA القديم'), findsOneWidget);
    expect(find.text('الرصد الساعي'), findsOneWidget);
    expect(find.text('الرصد اليومي'), findsOneWidget);
    expect(find.text('مراجعة الرصدات الواردة'), findsOneWidget);
    expect(find.text('تسجيل ظاهرة جوية'), findsOneWidget);
    expect(find.text('الرصد الزراعي'), findsOneWidget);
    expect(find.text('الرصد المناخي الساعي'), findsOneWidget);
    expect(find.text('رصد الأمطار'), findsOneWidget);
    expect(find.text('رصد التربة'), findsOneWidget);
    expect(find.text('بلاغ أعطال الأجهزة'), findsOneWidget);
    expect(find.text('بلاغ أعطال الاتصالات'), findsOneWidget);
    expect(find.text('بلاغات تقنية المعلومات'), findsOneWidget);
    expect(find.text('لوحة المدير العام'), findsOneWidget);
    expect(find.text('إدارة الشبكة والمحطات'), findsOneWidget);
    expect(find.text('إدارة تقنية المعلومات'), findsOneWidget);
    expect(find.text('إدارة الاتصالات'), findsOneWidget);
    expect(find.text('إدارة الورش والصيانة'), findsOneWidget);
    expect(find.text('تقارير الرصد الساعي'), findsOneWidget);
    expect(find.text('تقارير الرصد اليومي'), findsOneWidget);
    expect(find.text('تقارير المناخ الساعي'), findsOneWidget);
    expect(find.text('التقارير الزراعية'), findsOneWidget);
    expect(find.text('تقارير حرارة التربة'), findsOneWidget);
    expect(find.text('تقارير الأمطار'), findsOneWidget);
    expect(find.text('تقارير الظواهر الجوية'), findsOneWidget);
    expect(find.text('التحليل المناخي'), findsOneWidget);
    expect(find.text('مقارنة مراكز التنبؤ والمحطات'), findsOneWidget);
    expect(find.text('مراجعة وصول السلطات'), findsOneWidget);
    expect(find.text('السجلات المحلية'), findsOneWidget);
  });

  testWidgets('opens a module and clearly disables unverified data actions',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LegacyOperationsHubScreen()),
      ),
    );

    await tester.tap(find.text('إدارة تقنية المعلومات'));
    await tester.pumpAndSettle();

    expect(find.text('إجمالي البلاغات'), findsOneWidget);
    expect(find.text('المؤشرات'), findsOneWidget);
    expect(find.text('قائمة البلاغات'), findsOneWidget);
    expect(find.text('إدارة البلاغ'), findsOneWidget);
    expect(find.text('متوسط زمن الحل'), findsWidgets);
    expect(find.textContaining('عقد خادم موثقاً'), findsOneWidget);

    await tester.tap(find.text('قائمة البلاغات'));
    await tester.pumpAndSettle();
    for (final key in [
      'legacy-incident-refresh-unavailable',
      'legacy-incident-excel-unavailable',
      'legacy-incident-pdf-unavailable',
      'legacy-incident-print-unavailable',
    ]) {
      final button = tester.widget<OutlinedButton>(find.byKey(Key(key)));
      expect(button.onPressed, isNull);
    }
    expect(
      find.byTooltip(
        'غير متاح: لا توجد بيانات بلاغات مركزية موثقة لتصديرها إلى Excel.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('إدارة البلاغ'));
    await tester.pumpAndSettle();
    expect(
      find.byTooltip(
        'غير متاح: لم تعتمد واجهة رفع ملفات أو تخزين أدلة البلاغات بشكل آمن بعد.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('legacy-incident-save-unavailable')),
      findsOneWidget,
    );
  });
  testWidgets('opens a legacy catalogue form for the selected station',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('local-records-with-station'),
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );

    await tester.tap(find.text('الرصد الزراعي').first);
    await tester.pumpAndSettle();

    expect(find.text('حفظ على الجهاز فقط — لا اتصال بخادم METRA'), findsOneWidget);
    expect(find.textContaining('الرمز: agricultural'), findsOneWidget);
    expect(find.text('حفظ محلي (بدون خادم)'), findsOneWidget);
  });

  testWidgets('does not open a local form without a selected station',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );

    await tester.tap(find.text('الرصد الزراعي').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('اختر محطة من دليل المحطات أولاً'), findsOneWidget);
    expect(find.text('حفظ محلي (بدون خادم)'), findsNothing);
  });


  testWidgets('fails closed for server-backed legacy forms without an API client',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Remove the first pushed Navigator route before mounting the
    // station-scoped workspace; pumpWidget alone can preserve the old route.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );

    await tester.tap(find.text('الرصد الساعي').first);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('لم يتم تمرير عميل API موثوق'),
      findsOneWidget,
    );
  });


  testWidgets('fails closed for manager workspaces without required context',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LegacyOperationsHubScreen()),
      ),
    );

    await tester.tap(find.text('لوحة المدير العام').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('تتطلب إدارة المحطة حساباً مخولاً'), findsOneWidget);
  });

  testWidgets('fails closed for network directory without an API client',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LegacyOperationsHubScreen()),
      ),
    );

    await tester.tap(find.text('إدارة الشبكة والمحطات').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('لا يوجد عميل API موثوق'), findsOneWidget);
  });


  testWidgets('shows telecom manager filters and disabled workflow actions',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await tester.tap(find.text('إدارة الاتصالات'));
    await tester.pumpAndSettle();

    expect(find.text('قائمة البلاغات'), findsOneWidget);
    await tester.tap(find.text('قائمة البلاغات'));
    await tester.pumpAndSettle();
    expect(find.text('حالة البلاغ'), findsOneWidget);
    expect(find.text('الأهمية / الشدة'), findsOneWidget);
    expect(find.text('قائمة البلاغات غير متاحة'), findsOneWidget);

    await tester.tap(find.text('إدارة البلاغ'));
    await tester.pumpAndSettle();
    expect(find.text('نوع الجهاز أو المشكلة'), findsOneWidget);
    expect(find.text('إرفاق صور أو ملفات داعمة'), findsOneWidget);
  });

  testWidgets('shows workshop repair progress and assignment fields',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await tester.tap(find.text('إدارة الورش والصيانة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إدارة البلاغ'));
    await tester.pumpAndSettle();

    expect(find.text('نسبة تقدم الإصلاح'), findsOneWidget);
    expect(find.text('الفني المسؤول'), findsOneWidget);
    expect(find.text('تاريخ الإصلاح المتوقع'), findsOneWidget);
  });


  testWidgets('network manager dashboard counts actual station API records',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const station = {
      'id': '11111111-1111-4111-8111-111111111111',
      'name_ar': 'محطة اختبار',
      'name_en': 'Test Station',
      'station_type': 'automatic',
      'operational_status': 'operational',
      'approval_status': 'approved',
      'is_demo': false,
      'local_station_code': 'T-01',
    };
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async => http.Response.bytes(
        utf8.encode(jsonEncode([station])),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      )),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(api: api),
        ),
      ),
    );
    await tester.tap(find.text('إدارة الشبكة والمحطات'));
    await tester.pumpAndSettle();

    expect(find.text('مؤشرات دليل المحطات'), findsOneWidget);
    expect(find.text('إجمالي المحطات المعروضة'), findsOneWidget);
    expect(find.text('حسب نوع المحطة'), findsOneWidget);
    expect(find.text('automatic'), findsOneWidget);
    expect(find.text('حسب الحالة التشغيلية المسجلة'), findsOneWidget);
    api.close();
  });


  testWidgets('fault capture forms expose distinct conditional legacy fields',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );

    await tester.tap(find.text('بلاغ أعطال الأجهزة').first);
    await tester.pumpAndSettle();
    expect(find.text('نوع البلاغ'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل جهاز').last);
    await tester.pumpAndSettle();
    expect(find.text('تاريخ ووقت عطل الجهاز'), findsOneWidget);
    expect(find.text('تاريخ ووقت مشكلة القياس اليدوي'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل قياس يدوي').last);
    await tester.pumpAndSettle();
    expect(find.text('تاريخ ووقت مشكلة القياس اليدوي'), findsOneWidget);
    expect(find.text('تاريخ ووقت عطل الجهاز'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ أعطال الاتصالات').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('هاتف').last);
    await tester.pumpAndSettle();
    expect(find.text('الهاتف — النوع'), findsOneWidget);
    expect(find.text('البرج — الارتفاع بالمتر'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('برج اتصالات').last);
    await tester.pumpAndSettle();
    expect(find.text('البرج — الارتفاع بالمتر'), findsOneWidget);
    expect(find.text('الهاتف — النوع'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغات تقنية المعلومات').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساعي سينوب').last);
    await tester.pumpAndSettle();
    expect(find.text('الحقل الذي به المشكلة'), findsOneWidget);
    expect(find.text('تصفية حالة'), findsNothing);
  });


  testWidgets('local records workspace is station-scoped and exposes safe local actions',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await LocalCatalogRecordStore.instance.ensureLoaded();
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اختر محطة أولاً'), findsOneWidget);

    // Pop the pushed child route before rebuilding the station-aware root.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('station-scoped-local-records-root'),
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();

    final visibleText = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .where((value) => value.trim().isNotEmpty)
        .toList(growable: false);
    expect(
      find.text('تخزين محلي خاص بالحساب والمحطة'),
      findsOneWidget,
      reason: 'Visible local-record screen text: $visibleText',
    );
    expect(find.text('بحث في السجلات المحلية'), findsOneWidget);
    expect(find.text('إظهار السجلات المؤرشفة'), findsOneWidget);
    expect(find.text('لا توجد سجلات محلية مطابقة لهذه المحطة والحساب.'), findsOneWidget);
  });


  testWidgets('local records can be searched, archived and restored durably',
      (tester) async {
    final store = LocalCatalogRecordStore.instance;
    await store.ensureLoaded();
    const station = 'local-record-lifecycle-station';
    final record = store.upsert(
      stationId: station,
      formType: 'rainfall',
      values: const {'amount': 12.5, 'notes': 'night rainfall lifecycle'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(
            stationId: station,
          ),
        ),
      ),
    );
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();

    expect(find.text('rainfall'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'night rainfall lifecycle');
    await tester.pumpAndSettle();
    expect(find.text('rainfall'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إجراءات السجل المحلي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أرشفة محلية'));
    await tester.pumpAndSettle();
    expect(await store.flush(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('لا توجد سجلات محلية مطابقة لهذه المحطة والحساب.'), findsOneWidget);

    await tester.tap(find.text('إظهار السجلات المؤرشفة'));
    await tester.pumpAndSettle();
    expect(find.text('rainfall'), findsOneWidget);
    await tester.tap(find.byTooltip('إجراءات السجل المحلي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('استعادة'));
    await tester.pumpAndSettle();
    expect(await store.flush(), isTrue);
    await tester.pumpAndSettle();
    expect(store.getById(record.id)?.status.name, 'localSaved');
  });

  testWidgets('local record deletion requires confirmation and removes only local data',
      (tester) async {
    final store = LocalCatalogRecordStore.instance;
    await store.ensureLoaded();
    const station = 'local-record-delete-station';
    final record = store.upsert(
      stationId: station,
      formType: 'soil',
      values: const {'depth_5cm': 18.2},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: station),
        ),
      ),
    );
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إجراءات السجل المحلي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف محلي'));
    await tester.pumpAndSettle();

    expect(find.text('حذف السجل المحلي؟'), findsOneWidget);
    expect(store.getById(record.id), isNotNull);
    await tester.tap(find.text('حذف محلياً'));
    await tester.pumpAndSettle();
    expect(await store.flush(), isTrue);
    await tester.pumpAndSettle();
    expect(store.getById(record.id), isNull);
    expect(find.text('لا توجد سجلات محلية مطابقة لهذه المحطة والحساب.'), findsOneWidget);
  });


  testWidgets('forecast-centre workspace is reachable and fails closed without API',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    final forecastModule = find.text('مقارنة مراكز التنبؤ والمحطات');
    await tester.scrollUntilVisible(
      forecastModule,
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(forecastModule);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('تتطلب مقارنة المحطات اتصالاً بواجهة API موثوقة'),
      findsOneWidget,
    );
    expect(find.text('اختر محطتين على الأقل'), findsNothing);
  });

  testWidgets('authority access workspace is reachable and fails closed without API',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    final authorityModule = find.text('مراجعة وصول السلطات');
    await tester.scrollUntilVisible(
      authorityModule,
      320,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(authorityModule);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('تتطلب مراجعة وصول السلطات جلسة مصادقاً عليها'),
      findsOneWidget,
    );
    expect(find.text('مراجعة وصول السلطات'), findsOneWidget);
  });

}
