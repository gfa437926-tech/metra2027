import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/reports/observation_reports_screen.dart';

void main() {
  testWidgets('shows report filters and honest unavailable state',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen()),
      ),
    );

    expect(find.text('تقارير الرصد'), findsOneWidget);
    expect(find.text('نوع التقرير'), findsOneWidget);
    expect(find.text('تحديد فترة التقرير'), findsNothing);
    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
    expect(find.text('المحطة'), findsNothing);
    expect(find.text('تصدير Excel'), findsOneWidget);
    expect(find.text('تصدير PDF'), findsOneWidget);
    expect(
      find.textContaining('لا توجد نتائج أو أرقام أو ملفات تصدير'),
      findsOneWidget,
    );
  });

  testWidgets('does not enable report filters before a results API exists',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(initialType: 'الأمطار'),
        ),
      ),
    );

    final search = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(search.enabled, isFalse);
    final periodButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'كل الفترات'),
    );
    expect(periodButton.onPressed, isNull);
    expect(
      tester.widgetList<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      ).skip(1).every((filter) => filter.enabled == false),
      isTrue,
    );
  });

  testWidgets('allows selecting a report category without loading fake data',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen()),
      ),
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرصد الساعي').last);
    await tester.pumpAndSettle();

    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
  });

  testWidgets('opens a legacy report destination with its category selected',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(initialType: 'التحليل المناخي'),
        ),
      ),
    );

    expect(find.text('التحليل المناخي'), findsOneWidget);
    expect(find.text('محطات المقارنة المتعددة'), findsOneWidget);
    expect(find.text('النطاق الساعي UTC'), findsOneWidget);
    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
  });

}
