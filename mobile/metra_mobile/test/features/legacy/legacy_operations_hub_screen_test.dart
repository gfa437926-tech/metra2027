import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/features/legacy/legacy_operations_hub_screen.dart';
import 'package:metra_mobile/features/workspaces/general_director_workspace_screen.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';

class _MemoryCatalogSecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

Future<void> _scrollUntilVisible(WidgetTester tester, Finder finder) async {
  // These screens use eager ListView children, so the target is already in
  // the element tree. ensureVisible scrolls its actual ancestor and avoids
  // selecting an unrelated/offstage Scrollable from a previous route.
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
  } else {
    const interval = Duration(milliseconds: 50);
    var elapsed = Duration.zero;
    List<Scrollable> activeVerticalScrollables() => tester
        .widgetList<Scrollable>(find.byType(Scrollable))
        .where((scrollable) => scrollable.axisDirection == AxisDirection.down)
        .toList(growable: false);
    while (finder.evaluate().isEmpty &&
        activeVerticalScrollables().isEmpty &&
        elapsed < const Duration(seconds: 5)) {
      await tester.pump(interval);
      elapsed += interval;
    }
    if (activeVerticalScrollables().isEmpty) {
      throw TestFailure(
        'Target was not built and the active screen has no vertical scrollable: $finder',
      );
    }
    for (final scrollable in activeVerticalScrollables()) {
      final state = tester.state<ScrollableState>(find.byWidget(scrollable));
      if (state.position.hasPixels) state.position.jumpTo(0);
    }
    await tester.pumpAndSettle();
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await tester.pumpAndSettle();
      return;
    }
    var attempts = 0;
    while (finder.evaluate().isEmpty && attempts < 40) {
      final candidates = activeVerticalScrollables();
      if (candidates.isEmpty) break;
      await tester.drag(
        find.byWidget(candidates.last),
        const Offset(0, -300),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      attempts++;
    }
    if (finder.evaluate().isEmpty) {
      throw TestFailure('Target was not built after scrolling the active screen: $finder');
    }
    await tester.ensureVisible(finder.first);
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    // Each widget test gets an isolated protected-storage adapter and catalogue
    // store. Reusing the singleton across fake-async zones can leave queued
    // persistence futures attached to a previous test's plugin instance.
    SharedPreferences.setMockInitialValues({});
    final backend = _MemoryCatalogSecureBackend()
      // Mark the protected snapshot as an existing empty store. This keeps
      // widget tests off the legacy SharedPreferences migration channel; that
      // migration is covered by the secure-store tests themselves.
      ..values['metra2027.local_catalog_records.v1'] = '[]';
    LocalCatalogRecordStore.resetForTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    );
    await LocalCatalogRecordStore.instance.ensureLoaded();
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
    expect(find.text('بلاغ أعطال FTN ونقل الملفات'), findsOneWidget);
    expect(find.text('بلاغات تقنية المعلومات'), findsOneWidget);
    expect(find.text('لوحة المدير العام'), findsOneWidget);
    expect(find.text('إدارة الشبكة والمحطات'), findsOneWidget);
    expect(find.text('إدارة تقنية المعلومات'), findsOneWidget);
    expect(find.text('إدارة الاتصالات'), findsOneWidget);
    expect(find.text('إدارة الورش والصيانة'), findsOneWidget);
    expect(find.text('واجهة المدقق العام'), findsOneWidget);
    expect(find.text('واجهة رئيس المحطة'), findsOneWidget);
    expect(find.text('إدارة شعبة الرصد'), findsOneWidget);
    expect(find.text('إدارة شعبة المناخ'), findsOneWidget);
    expect(find.text('إدارة النظام والصلاحيات'), findsOneWidget);
    expect(find.text('إدارة الاتصالات وFTN'), findsOneWidget);
    expect(find.text('واجهة رئيس شعبة الشبكة'), findsOneWidget);
    expect(find.text('إدارة أعطال أجهزة الرصد'), findsOneWidget);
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

  testWidgets('filters the full legacy directory by interface category',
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

    expect(find.text('الرصد الساعي'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'الإدارة والأقسام'));
    await tester.pumpAndSettle();

    expect(find.text('واجهة المدقق العام'), findsOneWidget);
    expect(find.text('إدارة الاتصالات وFTN'), findsOneWidget);
    expect(find.text('لوحة المدير العام'), findsOneWidget);
    expect(find.text('الرصد الساعي'), findsNothing);
    expect(find.text('تقارير الأمطار'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'التقارير والتحليل'));
    await tester.pumpAndSettle();
    expect(find.text('تقارير الأمطار'), findsOneWidget);
    expect(find.text('التحليل المناخي'), findsOneWidget);
    expect(find.text('واجهة المدقق العام'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'الكل'));
    await tester.pumpAndSettle();
    expect(find.text('الرصد الساعي'), findsOneWidget);
    expect(find.text('واجهة المدقق العام'), findsOneWidget);
  });

  testWidgets('module directory labels server, device-local and disabled scopes',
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

    expect(find.text('محلي على الجهاز — بلا مزامنة'), findsWidgets);
    expect(find.text('مرتبط بعقود الرصد الخادمية'), findsWidgets);
    expect(find.text('سجلات محلية — الأرشيف المركزي غير متاح'), findsWidgets);
    expect(find.text('واجهة فقط — بانتظار عقود الخادم'), findsWidgets);
    expect(find.text('إدارة عبر API وصلاحيات الخادم'), findsWidgets);
    expect(find.text('قراءة دليل المحطات عبر API'), findsOneWidget);
    expect(find.text('مقارنة جغرافية من دليل API فقط'), findsOneWidget);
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

    await _scrollUntilVisible(tester, find.text('إدارة تقنية المعلومات'));

    await tester.tap(find.text('إدارة تقنية المعلومات'));
    await tester.pumpAndSettle();

    expect(find.text('نظرة عامة'), findsOneWidget);
    expect(find.text('نطاق القسم'), findsOneWidget);
    expect(find.text('دورة المعالجة'), findsOneWidget);
    expect(find.text('الضوابط'), findsOneWidget);
    expect(find.text('الأجهزة ومحطات العمل'), findsOneWidget);
    await tester.tap(find.text('دورة المعالجة'));
    await tester.pumpAndSettle();
    expect(find.text('استلام البلاغ وتحديد الخدمة المتأثرة'), findsOneWidget);
    expect(find.textContaining('لا توجد أرقام تجريبية'), findsOneWidget);
  });
  testWidgets('opens department workspace tabs and preserves the API contract gate',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await _scrollUntilVisible(tester, find.text('واجهة المدقق العام'));
    await tester.tap(find.text('واجهة المدقق العام'));
    await tester.pumpAndSettle();

    expect(find.text('الرئيسية'), findsOneWidget);
    expect(find.text('اختصاصات الدور'), findsOneWidget);
    expect(find.text('سير العمل'), findsOneWidget);
    expect(find.text('الحوكمة'), findsOneWidget);
    expect(find.text('قائمة المراجعات المطلوبة'), findsOneWidget);
    expect(find.textContaining('لا توجد طوابير أو أرقام افتراضية'), findsOneWidget);

    await tester.tap(find.text('سير العمل'));
    await tester.pumpAndSettle();
    expect(find.text('مطابقة الحقول والتوقيت وهوية المحطة'), findsOneWidget);
  });

  testWidgets('opens network chief and observation equipment fault workspaces',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );

    await tester.tap(find.text('واجهة رئيس شعبة الشبكة'));
    await tester.pumpAndSettle();
    expect(find.text('جاهزية شبكة المحطات وروابط الاتصال'), findsOneWidget);
    expect(find.text('اختصاصات الدور'), findsOneWidget);
    expect(find.textContaining('لا توجد طوابير أو أرقام افتراضية'), findsOneWidget);
    await tester.tap(find.text('سير العمل'));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة أدلة جاهزية الاتصال وتوقيت القياس'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('إدارة أعطال أجهزة الرصد'));
    await tester.pumpAndSettle();
    expect(find.text('نوع الجهاز ورقمه التعريفي'), findsOneWidget);
    expect(find.text('توثيق إعادة الجهاز للخدمة'), findsOneWidget);
    expect(find.text('اختصاصات الدور'), findsOneWidget);
    await tester.tap(find.text('سير العمل'));
    await tester.pumpAndSettle();
    expect(find.text('إثبات إعادة الجهاز للخدمة من الجهة المخولة'), findsOneWidget);
  });

  testWidgets('opens station, observation, climate and system role workspaces',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );

    final cases = <(String, String)>[
      ('واجهة رئيس المحطة', 'مراجعة اكتمال الرصدات الساعية واليومية'),
      ('إدارة شعبة الرصد', 'التحقق من الاكتمال والاتساق الزمني'),
      ('إدارة شعبة المناخ', 'مراجعة الفجوات والقيم الشاذة وجودة البيانات'),
      ('إدارة النظام والصلاحيات', 'مراجعة عضويات السلطات ونطاقاتها'),
    ];

    for (final item in cases) {
      await _scrollUntilVisible(tester, find.text(item.$1));
      await tester.tap(find.text(item.$1));
      await tester.pumpAndSettle();
      expect(find.text('اختصاصات الدور'), findsOneWidget);
      await tester.tap(find.text('سير العمل'));
      await tester.pumpAndSettle();
      expect(find.text(item.$2), findsOneWidget);
      expect(find.textContaining('لا توجد طوابير أو أرقام افتراضية'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('opens the dedicated FTN communications workspace',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );

    await tester.tap(find.text('إدارة الاتصالات وFTN'));
    await tester.pumpAndSettle();
    expect(find.text('مركز الاتصالات وFTN'), findsOneWidget);
    expect(find.text('طوابير النقل'), findsOneWidget);
    expect(find.text('الروابط والتشخيص'), findsOneWidget);
    expect(find.text('مصدر FTN غير موصول'), findsOneWidget);

    await tester.tap(find.text('طوابير النقل'));
    await tester.pumpAndSettle();
    expect(find.text('طابور FTN غير متصل'), findsOneWidget);
    expect(find.textContaining('لن تظهر ملفات أو حالات افتراضية'), findsOneWidget);

    await tester.tap(find.text('الروابط والتشخيص'));
    await tester.pumpAndSettle();
    expect(find.text('تشخيص الروابط غير متاح'), findsOneWidget);
  });

  testWidgets('opens a legacy catalogue form for the selected station',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('legacy-hub-with-selected-station'),
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );

    await _scrollUntilVisible(tester, find.text('الرصد الزراعي').first);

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

    await _scrollUntilVisible(tester, find.text('الرصد الزراعي').first);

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

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('legacy-hub-with-selected-station'),
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );

    await _scrollUntilVisible(tester, find.text('الرصد الساعي').first);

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

    await _scrollUntilVisible(tester, find.text('لوحة المدير العام'));

    await tester.tap(find.text('لوحة المدير العام').first);
    await tester.pumpAndSettle();
    expect(find.byType(GeneralDirectorWorkspaceScreen), findsOneWidget);
    expect(find.textContaining('غير موصولة حالياً بعقد API'), findsOneWidget);
    expect(find.text('الرؤية العامة'), findsOneWidget);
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

    await _scrollUntilVisible(tester, find.text('إدارة الشبكة والمحطات'));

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
    await _scrollUntilVisible(tester, find.text('إدارة الاتصالات'));
    await tester.tap(find.text('إدارة الاتصالات'));
    await tester.pumpAndSettle();

    expect(find.text('نطاق القسم'), findsOneWidget);
    expect(find.text('روابط المحطات'), findsNothing);
    expect(find.text('وسائط الاتصال'), findsOneWidget);
    await tester.tap(find.text('دورة المعالجة'));
    await tester.pumpAndSettle();
    expect(find.text('استلام بلاغ الاتصال وربطه بالمحطة والرابط'), findsOneWidget);
    expect(find.textContaining('لا توجد أرقام تجريبية'), findsOneWidget);
  });

  testWidgets('shows workshop repair progress and assignment fields',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await _scrollUntilVisible(tester, find.text('إدارة الورش والصيانة'));
    await tester.tap(find.text('إدارة الورش والصيانة'));
    await tester.pumpAndSettle();
    expect(find.text('نظرة عامة'), findsOneWidget);
    expect(find.text('الصيانة الوقائية'), findsOneWidget);
    expect(find.text('المعايرة'), findsOneWidget);
    expect(find.text('قطع الغيار'), findsOneWidget);
    expect(find.text('جاهزية أجهزة الرصد'), findsOneWidget);
    await tester.tap(find.text('دورة المعالجة'));
    await tester.pumpAndSettle();
    expect(find.text('استلام طلب الصيانة وتحديد الأصل'), findsOneWidget);
    expect(find.text('اختبار ما بعد الإصلاح والتحقق الفني'), findsOneWidget);
    await tester.tap(find.text('الضوابط'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا يُعلن الجهاز معاداً للخدمة'), findsOneWidget);
  });


  testWidgets('network manager dashboard counts actual station API records',
      (tester) async {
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
        utf8.encode(jsonEncode(
          request.url.queryParameters['offset'] == '0' ? [station] : [],
        )),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      )),
    );
    String? selectedStationId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(
            api: api,
            onStationSelected: (id) => selectedStationId = id,
          ),
        ),
      ),
    );
    await _scrollUntilVisible(tester, find.text('إدارة الشبكة والمحطات'));
    await tester.tap(find.text('إدارة الشبكة والمحطات'));
    await tester.pumpAndSettle();

    expect(find.text('مؤشرات دليل المحطات'), findsOneWidget);
    expect(find.text('إجمالي المحطات المعروضة'), findsOneWidget);
    expect(find.text('حسب نوع المحطة'), findsOneWidget);
    expect(find.text('automatic'), findsOneWidget);
    expect(find.text('حسب الحالة التشغيلية المسجلة'), findsOneWidget);

    await tester.tap(find.text('دليل المحطات'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.list_alt));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محطة اختبار'));
    await tester.pumpAndSettle();
    expect(selectedStationId, '11111111-1111-4111-8111-111111111111');
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    // The general director receives a dedicated cross-sector executive
    // workspace, not a station-scoped administration screen.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('لوحة المدير العام'));
    await tester.tap(find.text('لوحة المدير العام'));
    await tester.pumpAndSettle();
    expect(find.byType(GeneralDirectorWorkspaceScreen), findsOneWidget);
    expect(find.text('قطاعات العمل'), findsOneWidget);
    expect(find.text('المؤشرات والتقارير'), findsOneWidget);
    expect(find.textContaining('غير موصولة حالياً بعقد API'), findsOneWidget);

    await tester.tap(find.text('قطاعات العمل'));
    await tester.pumpAndSettle();
    expect(find.text('شبكة المحطات'), findsOneWidget);
    expect(find.text('جودة الرصد والنشرات'), findsOneWidget);

    await tester.tap(find.text('المؤشرات والتقارير'));
    await tester.pumpAndSettle();
    expect(find.text('بانتظار مصدر بيانات API موثوق'), findsWidgets);

    await tester.tap(find.text('الحوكمة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا تظهر أعداد المحطات'), findsOneWidget);

    api.close();
  });


  testWidgets('fault capture forms expose distinct conditional legacy fields',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2200);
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

    await _scrollUntilVisible(tester, find.text('بلاغ أعطال الأجهزة').first);

    await tester.tap(find.text('بلاغ أعطال الأجهزة').first);
    await tester.pumpAndSettle();
    expect(find.text('نوع البلاغ'), findsOneWidget);
    final equipmentMode = find.byType(DropdownButtonFormField<String>).first;
    await tester.tap(equipmentMode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل جهاز').last);
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('تاريخ ووقت عطل الجهاز'));
    expect(find.text('تاريخ ووقت عطل الجهاز'), findsOneWidget);

    await tester.ensureVisible(equipmentMode);
    await tester.tap(equipmentMode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل قياس يدوي').last);
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('تاريخ ووقت مشكلة القياس اليدوي'));
    expect(find.text('تاريخ ووقت مشكلة القياس اليدوي'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('بلاغ أعطال الاتصالات').first);
    await tester.tap(find.text('بلاغ أعطال الاتصالات').first);
    await tester.pumpAndSettle();
    expect(find.text('فئة جهاز الاتصالات'), findsOneWidget);
    final telecomCategory = find.byType(DropdownButtonFormField<String>).first;
    await tester.tap(telecomCategory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('هاتف').last);
    await tester.pumpAndSettle();
    expect(find.text('الهاتف — النوع'), findsOneWidget);
    await tester.ensureVisible(telecomCategory);
    await tester.tap(telecomCategory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('برج اتصالات').last);
    await tester.pumpAndSettle();
    expect(find.text('البرج — الارتفاع بالمتر'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('بلاغ أعطال FTN ونقل الملفات').first);
    await tester.tap(find.text('بلاغ أعطال FTN ونقل الملفات').first);
    await tester.pumpAndSettle();
    expect(find.text('فئة جهاز الاتصالات'), findsOneWidget);
    final ftnCategory = find.byType(DropdownButtonFormField<String>).first;
    await tester.tap(ftnCategory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('FTN / نقل ملفات').last);
    await tester.pumpAndSettle();
    expect(find.text('FTN — رمز المحطة / رابط الاتصال'), findsOneWidget);
    expect(find.text('FTN — اتجاه النقل'), findsOneWidget);
    expect(find.text('FTN — نوع الملف / النشرة'), findsOneWidget);
    expect(find.text('FTN — مرجع الرسالة / اسم الملف'), findsOneWidget);
    expect(find.text('FTN — وقت آخر نقل ناجح UTC'), findsOneWidget);
    expect(find.text('FTN — نوع مشكلة النقل'), findsOneWidget);
    expect(find.text('FTN — رمز الخطأ / رسالة النظام'), findsOneWidget);
    expect(find.text('FTN — أثر المشكلة على وصول النشرات'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('بلاغات تقنية المعلومات').first);
    await tester.tap(find.text('بلاغات تقنية المعلومات').first);
    await tester.pumpAndSettle();
    final bulletinType = find.byType(DropdownButtonFormField<String>).first;
    await tester.tap(bulletinType);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساعي سينوب').last);
    await tester.pumpAndSettle();
    expect(find.text('الحقل الذي به المشكلة'), findsOneWidget);
    expect(find.text('تصفية حالة'), findsNothing);
  });


  testWidgets('local records workspace is station-scoped and exposes safe local actions',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LegacyOperationsHubScreen())),
    );
    await _scrollUntilVisible(tester, find.text('السجلات المحلية'));
    await _scrollUntilVisible(tester, find.text('السجلات المحلية'));
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اختر محطة أولاً'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('legacy-hub-with-selected-station'),
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: 'station-test'),
        ),
      ),
    );
    await _scrollUntilVisible(tester, find.text('السجلات المحلية'));
    await tester.tap(find.text('السجلات المحلية'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('السجلات المحلية'), findsOneWidget);
    expect(LocalCatalogRecordStore.instance.isLoaded, isTrue);
    expect(
      LocalCatalogRecordStore.instance.lastPersistError,
      isNull,
      reason: LocalCatalogRecordStore.instance.lastPersistError,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await _scrollUntilVisible(tester, find.text('تخزين محلي خاص بالحساب والمحطة'));
    expect(find.text('تخزين محلي خاص بالحساب والمحطة'), findsOneWidget);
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
    await tester.pump();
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
    await _scrollUntilVisible(tester, find.text('السجلات المحلية'));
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
    await tester.pump();
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LegacyOperationsHubScreen(stationId: station),
        ),
      ),
    );
    await _scrollUntilVisible(tester, find.text('السجلات المحلية'));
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
    await _scrollUntilVisible(tester, find.text('مقارنة مراكز التنبؤ والمحطات'));
    await tester.tap(find.text('مقارنة مراكز التنبؤ والمحطات'));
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
    await _scrollUntilVisible(tester, find.text('مراجعة وصول السلطات'));
    await tester.tap(find.text('مراجعة وصول السلطات'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('تتطلب مراجعة وصول السلطات جلسة مصادقاً عليها'),
      findsOneWidget,
    );
    expect(find.text('مراجعة وصول السلطات'), findsOneWidget);
  });


  testWidgets('module directory search filters titles and clears back to all modules',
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

    await tester.enterText(
      find.byKey(const ValueKey('legacy-module-search')),
      'عضويات السلطات',
    );
    await tester.pump();

    expect(find.text('مراجعة وصول السلطات'), findsOneWidget);
    expect(find.text('الرصد الزراعي'), findsNothing);

    await tester.tap(find.byTooltip('مسح البحث'));
    await tester.pump();

    // Clearing restores the full catalogue; the matching module may be below
    // the viewport, so verify the count and scroll it into view before lookup.
    expect(find.text('36 / 36'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('مراجعة وصول السلطات'),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('مراجعة وصول السلطات'), findsOneWidget);
  });

}
