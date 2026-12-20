import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:metra_mobile/features/observations/local_catalog_records_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    MetraLocalSecureStore.useSharedPreferencesForTesting();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LocalCatalogRecordStore.resetForTesting();
    final store = LocalCatalogRecordStore.instance;
    store.setActiveAccountKey('account-a');
    await store.ensureLoaded();
    store.upsert(
      id: 'rainfall-record-1',
      stationId: 'station-1',
      formType: 'rainfall',
      values: const {
        'rainAmount': '8.5',
        'snowDepth': '#',
        'observationDate': '2026-12-20',
        'responsibilityAgreement': true,
      },
    );
    expect(await store.flush(), isTrue);
  });

  testWidgets('record detail uses Arabic catalogue labels, units and local status',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LocalCatalogRecordsScreen(
          stationId: 'station-1',
          formType: 'rainfall',
          titleAr: 'رصد الأمطار',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('محلي ·'), findsOneWidget);
    await tester.tap(find.textContaining('محلي ·'));
    await tester.pumpAndSettle();

    expect(find.text('تفاصيل القياسات والحقول'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -650));
    await tester.pump();
    expect(find.text('هطول مم'), findsOneWidget);
    expect(find.text('8.5 mm'), findsOneWidget);
    expect(find.text('ثلج سم'), findsOneWidget);
    expect(find.text('# cm'), findsOneWidget);
    expect(find.text('إقرار'), findsOneWidget);
    expect(find.text('نعم'), findsOneWidget);
    expect(find.text('محفوظ محلياً على الجهاز'), findsOneWidget);
    expect(find.text('rainAmount'), findsNothing);
  });
}
