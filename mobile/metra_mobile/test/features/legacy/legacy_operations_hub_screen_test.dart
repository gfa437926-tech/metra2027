import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/legacy/legacy_operations_hub_screen.dart';

void main() {
  testWidgets('lists all inventoried legacy manager and reporting workspaces',
      (tester) async {
    await tester.view.setPhysicalSize(const Size(1200, 5000));
    await tester.view.setDevicePixelRatio(1);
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
  });

  testWidgets('opens a module and clearly disables unverified data actions',
      (tester) async {
    await tester.view.setPhysicalSize(const Size(1200, 1800));
    await tester.view.setDevicePixelRatio(1);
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
    expect(find.text('التشغيل والبيانات غير موصولين بعد'), findsOneWidget);
    expect(find.textContaining('عقد خادم 2027 موثق ومختبر'), findsOneWidget);
  });
  testWidgets('opens a legacy catalogue form for the selected station',
      (tester) async {
    await tester.view.setPhysicalSize(const Size(1200, 1200));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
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
    await tester.view.setPhysicalSize(const Size(1200, 1200));
    await tester.view.setDevicePixelRatio(1);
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
    await tester.view.setPhysicalSize(const Size(1200, 1200));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
    await tester.view.setPhysicalSize(const Size(1200, 1600));
    await tester.view.setDevicePixelRatio(1);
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
    await tester.view.setPhysicalSize(const Size(1200, 1600));
    await tester.view.setDevicePixelRatio(1);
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

}
