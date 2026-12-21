import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/features/home/metra_home.dart';

void main() {
  late MetraApiClient api;

  setUp(() {
    api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
  });

  tearDown(() => api.close());

  testWidgets('overview shows operational shortcuts and honest integration state',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MetraHome(
          api: api,
          userId: 'account-a',
          userEmail: 'operator@example.test',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('مركز تشغيل METRA 2027 للرصد والمراجعة والتوثيق المناخي.'), findsOneWidget);
    expect(find.text('operator@example.test'), findsOneWidget);
    expect(find.text('عنوان API مضبوط'), findsOneWidget);
    expect(find.text('لم تُحدد محطة'), findsOneWidget);
    expect(find.text('دليل المحطات'), findsOneWidget);
    expect(find.text('بدء الرصد'), findsOneWidget);
    expect(find.text('مراجعة الرصدات'), findsOneWidget);
    expect(find.text('CLIMATOL'), findsOneWidget);
    expect(find.text('التقارير'), findsNWidgets(2));
    expect(find.text('إدارة المحطة'), findsNWidgets(2));
    expect(find.text('الإشعارات'), findsNWidgets(2));
    final dashboardScroll = find.descendant(
      of: find.byKey(const ValueKey('metra-home-overview-scroll')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('حالة مصادر البيانات'),
      360,
      scrollable: dashboardScroll,
    );
    await tester.scrollUntilVisible(
      find.textContaining('لا تعرض هذه الصفحة قيماً أرصادية أو أعداداً تقديرية'),
      360,
      scrollable: dashboardScroll,
    );
    expect(
      find.textContaining('ضبط عنوان API لا يعني أن الاتصال بالخادم'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.textContaining('لا تُعرض على أنها أُرسلت إلى PostgreSQL'),
      360,
      scrollable: dashboardScroll,
    );
    expect(
      find.textContaining('لا تُعرض على أنها أُرسلت إلى PostgreSQL'),
      findsOneWidget,
    );
  });

  testWidgets('observation shortcut sends an unselected user to the station directory',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MetraHome(api: api, userId: 'account-a'),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('مراجعة الرصدات'));
    await tester.pump();
    await tester.tap(find.text('مراجعة الرصدات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('الخريطة'), findsOneWidget);
    expect(find.text('القائمة'), findsOneWidget);
    expect(
      find.text('اختر محطة من الدليل أولاً، ثم ستفتح مساحة العمل المطلوبة.'),
      findsOneWidget,
    );
  });
}
