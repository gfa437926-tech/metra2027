import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/reports/observation_reports_screen.dart';

void main() {
  testWidgets('shows report filters and honest unavailable state',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ObservationReportsScreen())),
    );

    expect(find.text('تقارير الرصد'), findsOneWidget);
    expect(find.text('نوع التقرير'), findsOneWidget);
    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
    expect(find.text('المحطة'), findsNothing);
    expect(find.text('تصدير Excel'), findsOneWidget);
    expect(find.text('تصدير PDF'), findsOneWidget);
    expect(find.text('إعادة ضبط الاختيارات'), findsOneWidget);
    expect(find.textContaining('لا توجد نتائج أو أرقام أو ملفات تصدير'), findsOneWidget);
  });

  testWidgets('allows local filter selection but keeps query and exports disabled',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen(initialType: 'الأمطار')),
      ),
    );

    final search = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(search.enabled, isFalse);

    final periodButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'كل الفترات'),
    );
    expect(periodButton.onPressed, isNotNull);

    final filters = tester.widgetList<DropdownButtonFormField<String>>(
      find.byType(DropdownButtonFormField<String>),
    ).toList();
    expect(filters.skip(1).every((filter) => filter.enabled), isTrue);

    for (final label in ['تطبيق عوامل التصفية', 'تصدير Excel', 'تصدير PDF']) {
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, label),
      );
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('allows selecting a report category without loading fake data',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ObservationReportsScreen())),
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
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
