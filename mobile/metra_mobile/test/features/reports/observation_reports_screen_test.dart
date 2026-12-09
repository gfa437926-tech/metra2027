import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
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

  testWidgets('allows local search while keeping central query and exports unavailable',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen(initialType: 'الأمطار')),
      ),
    );

    final search = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(search.enabled, isTrue);
    expect(find.text('السجلات المحلية على هذا الجهاز'), findsOneWidget);
    expect(find.text('اختر محطة لعرض سجلاتها المحلية'), findsOneWidget);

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

  testWidgets('station directory failures are visible and can be retried',
      (tester) async {
    var requests = 0;
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'access-token',
      client: MockClient((request) async {
        requests++;
        if (requests == 1) return http.Response('unavailable', 503);
        return http.Response('[]', 200);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ObservationReportsScreen(api: api)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعذر تحميل دليل المحطات'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();

    expect(requests, 2);
    expect(find.text('تعذر تحميل دليل المحطات'), findsNothing);
    expect(find.text('لا توجد محطات متاحة للاختيار'), findsOneWidget);
    api.close();
  });


  testWidgets('keeps local report data explicitly separate from central reports',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
    expect(find.text('السجلات المحلية على هذا الجهاز'), findsOneWidget);
    expect(find.textContaining('غير مرسلة وغير معتمدة'), findsOneWidget);
    expect(find.text('اختر محطة لعرض سجلاتها المحلية'), findsOneWidget);
  });

}
