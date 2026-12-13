import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/core/catalog_integration/local_catalog_record_store.dart';
import 'package:metra_mobile/features/reports/observation_reports_screen.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _scrollUntilVisible(WidgetTester tester, Finder finder) async {
  // Report controls are eager ListView children; prefer their real scroll
  // ancestor instead of assuming the first Scrollable is the right one.
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
  } else {
    final verticalScrollables = tester
        .widgetList<Scrollable>(find.byType(Scrollable))
        .where((scrollable) => scrollable.axisDirection == AxisDirection.down)
        .toList(growable: false);
    for (final scrollable in verticalScrollables) {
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
      final verticalScrollables = tester
          .widgetList<Scrollable>(find.byType(Scrollable))
          .where((scrollable) => scrollable.axisDirection == AxisDirection.down)
          .toList(growable: false);
      if (verticalScrollables.isEmpty) break;
      await tester.drag(
        find.byWidget(verticalScrollables.last),
        const Offset(0, -300),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      attempts++;
    }
    if (finder.evaluate().isEmpty) {
      throw TestFailure('Target was not built after scrolling the report screen: $finder');
    }
    await tester.ensureVisible(finder.first);
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MetraLocalSecureStore.useSharedPreferencesForTesting();
    LocalCatalogRecordStore.resetForTesting();
  });
  testWidgets('shows report filters and honest unavailable state',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ObservationReportsScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.text('تقارير الرصد'), findsOneWidget);
    expect(find.text('نوع التقرير'), findsOneWidget);
    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
    expect(find.text('المحطة'), findsNothing);
    expect(find.text('تصدير Excel'), findsOneWidget);
    expect(find.text('تصدير PDF'), findsOneWidget);
    expect(find.text('إعادة ضبط الاختيارات'), findsOneWidget);
    expect(find.textContaining('لا توجد نتائج أو أرقام أو ملفات تصدير'), findsOneWidget);
  });

  testWidgets('only rainfall data-availability filter is enabled locally',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ObservationReportsScreen(initialType: 'الأمطار')),
      ),
    );
    await tester.pumpAndSettle();

    final search = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(search.enabled, isTrue);
    await _scrollUntilVisible(
      tester,
      find.text('السجلات المحلية على هذا الجهاز'),
    );
    expect(find.text('السجلات المحلية على هذا الجهاز'), findsOneWidget);
    expect(find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'), findsOneWidget);

    final periodButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'كل الفترات'),
    );
    expect(periodButton.onPressed, isNotNull);

    final availability = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-حالة البيانات')),
    );
    final amountBand = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-فئة كمية الهطول')),
    );
    final province = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-المحافظة')),
    );
    expect(availability.onChanged, isNotNull);
    expect(amountBand.onChanged, isNull);
    expect(province.onChanged, isNull);

    final applyFilters = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'تطبيق عوامل التصفية'),
    );
    expect(applyFilters.onPressed, isNotNull);
    for (final label in ['تصدير Excel', 'تصدير PDF']) {
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, label),
      );
      expect(button.onPressed, isNull);
    }
  });

  testWidgets('soil depth and UTC filters are enabled for local soil records',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(initialType: 'حرارة التربة'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final depth = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-عمق القياس')),
    );
    final hour = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-ساعة الرصد UTC')),
    );
    expect(depth.onChanged, isNotNull);
    expect(hour.onChanged, isNotNull);
  });

  testWidgets('hourly climate UTC choices match the local catalogue',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(initialType: 'المناخ الساعي'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final hour = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-ساعة الرصد UTC')),
    );
    expect(hour.enabled, isTrue);
    final approval = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-حالة الاعتماد')),
    );
    expect(approval.onChanged, isNull);
  });

  testWidgets('allows selecting a report category without loading fake data',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ObservationReportsScreen())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرصد الساعي').last);
    await tester.pumpAndSettle();

    await _scrollUntilVisible(tester, find.text('مصدر التقارير غير مفعّل'));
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
    await tester.pumpAndSettle();

    expect(find.text('التحليل المناخي'), findsOneWidget);
    expect(find.text('محطات المقارنة المتعددة'), findsOneWidget);
    expect(find.text('النطاق الساعي UTC'), findsOneWidget);
    await _scrollUntilVisible(tester, find.text('مصدر التقارير غير مفعّل'));
    expect(find.text('مصدر التقارير غير مفعّل'), findsOneWidget);
    final hour = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const ValueKey('local-report-filter-النطاق الساعي UTC')),
    );
    expect(hour.onChanged, isNull);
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
    await _scrollUntilVisible(
      tester,
      find.text('السجلات المحلية على هذا الجهاز'),
    );
    expect(find.text('السجلات المحلية على هذا الجهاز'), findsOneWidget);
    expect(find.textContaining('غير مرسلة وغير معتمدة'), findsOneWidget);
    expect(find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'), findsOneWidget);
  });

  testWidgets('rainfall availability filter changes the local result count',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-filter-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-filter',
      formType: 'rainfall',
      values: const {'rainAmount': '#', 'snowDepth': '#'},
    );
    store.upsert(
      stationId: 'station-filter',
      formType: 'rainfall',
      values: const {'rainAmount': '12', 'snowDepth': '#'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-filter',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('عدد السجلات المطابقة: 2'));
    expect(find.text('عدد السجلات المطابقة: 2'), findsOneWidget);

    await _scrollUntilVisible(
      tester,
      find.byKey(const ValueKey('local-report-filter-حالة البيانات')),
    );
    await tester.tap(find.byKey(
      const ValueKey('local-report-filter-حالة البيانات'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('متوفرة').last);
    await tester.pumpAndSettle();

    expect(find.text('عدد السجلات المطابقة: 1'), findsOneWidget);

    await tester.tap(find.widgetWithText(
      OutlinedButton,
      'تطبيق عوامل التصفية',
    ));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('طُبقت المرشحات المحلية: 1 سجل مطابق'),
      findsOneWidget,
    );
  });

  testWidgets('soil depth and UTC selections filter the same local records',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-filter-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-filter',
      formType: 'soil',
      values: const {'utcTime': '00', 'soilTemp5cm': '18'},
    );
    store.upsert(
      stationId: 'station-filter',
      formType: 'soil',
      values: const {'utcTime': '06', 'soilTemp10cm': '17'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'حرارة التربة',
            initialStationId: 'station-filter',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('عدد السجلات المطابقة: 2'));
    expect(find.text('عدد السجلات المطابقة: 2'), findsOneWidget);

    await _scrollUntilVisible(
      tester,
      find.byKey(const ValueKey('local-report-filter-عمق القياس')),
    );
    await tester.tap(find.byKey(
      const ValueKey('local-report-filter-عمق القياس'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 سم').last);
    await tester.pumpAndSettle();
    expect(find.text('عدد السجلات المطابقة: 1'), findsOneWidget);

    await tester.tap(find.byKey(
      const ValueKey('local-report-filter-ساعة الرصد UTC'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('06').last);
    await tester.pumpAndSettle();
    expect(find.text('عدد السجلات المطابقة: 0'), findsOneWidget);
  });


  testWidgets('opens local report record details and copies its JSON',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-detail-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-detail',
      formType: 'rainfall',
      values: const {'rainAmount': '14', 'notes': 'local detail note'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-detail',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(tester, find.text('rainfall'));
    await tester.tap(find.text('rainfall'));
    await tester.pumpAndSettle();

    expect(find.textContaining('تفاصيل السجل المحلي'), findsOneWidget);
    expect(find.textContaining('"rainAmount": "14"'), findsOneWidget);
    expect(find.textContaining('"notes": "local detail note"'), findsOneWidget);
    expect(find.text('نسخ JSON'), findsOneWidget);
  });

  testWidgets('copies filtered station-scoped local records as CSV', (
    tester,
  ) async {
    var clipboardText = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText = (call.arguments as Map)['text'] as String? ?? '';
        return null;
      }
      if (call.method == 'Clipboard.getData') {
        return {'text': clipboardText};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-csv-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-csv',
      formType: 'rainfall',
      values: const {'rainAmount': '14,5', 'notes': 'rain "event"'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-csv',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(
      tester,
      find.byKey(const Key('reports-copy-local-csv')),
    );
    await tester.tap(find.byKey(const Key('reports-copy-local-csv')));
    await tester.pumpAndSettle();

    expect(find.textContaining('نُسخت بيانات CSV لـ 1 سجل محلي'), findsOneWidget);
    expect(
      find.textContaining('ليست تقارير مركزية معتمدة'),
      findsOneWidget,
    );

    final clipboard = await Clipboard.getData('text/plain');
    expect(clipboard?.text, isNotNull);
    expect(clipboard!.text, contains(String.fromCharCode(0xFEFF)));
    expect(clipboard.text, contains('"14,5"'));
    expect(clipboard.text, contains('"rain ""event"""'));
    expect(clipboard.text, isNot(contains('"""14,5"""')));
  });



  testWidgets('shows a recoverable message when local CSV clipboard fails', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-clipboard-failure-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-clipboard-failure',
      formType: 'rainfall',
      values: const {'rainAmount': '8'},
    );
    expect(await store.flush(), isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(
          code: 'clipboard_unavailable',
          message: 'Clipboard unavailable',
        );
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-clipboard-failure',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(
      tester,
      find.byKey(const Key('reports-copy-local-csv')),
    );
    await tester.tap(find.byKey(const Key('reports-copy-local-csv')));
    await tester.pumpAndSettle();

    expect(
      find.text('تعذر الوصول إلى الحافظة. حاول مرة أخرى.'),
      findsOneWidget,
    );
  });


  testWidgets('neutralizes spreadsheet formulas in local CSV exports', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-csv-security-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-csv-security',
      formType: 'rainfall',
      values: const {
        'rainAmount': '-12',
        'notes': '=HYPERLINK("https://example.invalid","open")',
      },
    );
    expect(await store.flush(), isTrue);

    var clipboardText = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText = (call.arguments as Map)['text'] as String? ?? '';
        return null;
      }
      if (call.method == 'Clipboard.getData') return {'text': clipboardText};
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-csv-security',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(
      tester,
      find.byKey(const Key('reports-copy-local-csv')),
    );
    await tester.tap(find.byKey(const Key('reports-copy-local-csv')));
    await tester.pumpAndSettle();

    expect(clipboardText, contains('"-12"'));
    expect(clipboardText, contains("'=HYPERLINK"));
  });

  testWidgets('reset clears a manually selected local report station', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-station-reset-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-reset-a',
      formType: 'rainfall',
      values: const {'rainAmount': '4'},
    );
    store.upsert(
      stationId: 'station-reset-b',
      formType: 'rainfall',
      values: const {'rainAmount': '9'},
    );
    expect(await store.flush(), isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(localStore: store),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(
      tester,
      find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'),
    );
    expect(
      find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('reports-local-station')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('station-reset-a').last);
    await tester.pumpAndSettle();

    expect(find.text('عدد السجلات المطابقة: 1'), findsOneWidget);

    await _scrollUntilVisible(tester, find.text('إعادة ضبط الاختيارات'));
    await tester.tap(find.text('إعادة ضبط الاختيارات'));
    await tester.pumpAndSettle();

    expect(
      find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'),
      findsOneWidget,
    );
    expect(find.text('عدد السجلات المطابقة: 1'), findsNothing);
  });

  testWidgets('clears a local CSV clipboard write if the account changes mid-copy', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-copy-owner');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-copy-owner',
      formType: 'rainfall',
      values: const {'rainAmount': '11', 'notes': 'private owner record'},
    );
    expect(await store.flush(), isTrue);

    final clipboardWriteStarted = Completer<void>();
    final finishClipboardWrite = Completer<void>();
    var clipboardText = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboardText = (call.arguments as Map)['text'] as String? ?? '';
        if (!clipboardWriteStarted.isCompleted) {
          clipboardWriteStarted.complete();
          await finishClipboardWrite.future;
        }
        return null;
      }
      if (call.method == 'Clipboard.getData') {
        return {'text': clipboardText};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-copy-owner',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollUntilVisible(
      tester,
      find.byKey(const Key('reports-copy-local-csv')),
    );
    await tester.tap(find.byKey(const Key('reports-copy-local-csv')));
    await clipboardWriteStarted.future;
    store.setActiveAccountKey('reports-next-owner');
    finishClipboardWrite.complete();
    await tester.pumpAndSettle();

    expect(clipboardText, isEmpty);
    expect(
      find.text('تعذر الوصول إلى الحافظة. حاول مرة أخرى.'),
      findsOneWidget,
    );
  });


  testWidgets('local report list refreshes on record writes and account changes',
      (tester) async {
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-reactive-account-a');
    await store.ensureLoaded();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObservationReportsScreen(
            initialType: 'الأمطار',
            initialStationId: 'station-reactive',
            localStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollUntilVisible(
      tester,
      find.text('السجلات المحلية على هذا الجهاز'),
    );
    expect(
      find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'),
      findsOneWidget,
    );

    store.upsert(
      stationId: 'station-reactive',
      formType: 'rainfall',
      values: const {'rainAmount': '7'},
    );
    expect(await store.flush(), isTrue);
    await tester.pump();
    expect(find.text('عدد السجلات المطابقة: 1'), findsOneWidget);
    expect(find.text('لا توجد سجلات محلية مطابقة لهذه المحطة والبحث.'), findsNothing);

    store.setActiveAccountKey('reports-reactive-account-b');
    await tester.pump();
    expect(
      find.text('لا توجد سجلات محلية بمحطة محددة لهذا الحساب.'),
      findsOneWidget,
    );
    expect(find.text('rainfall'), findsNothing);
  });


  testWidgets('report workspace follows the selected station from its parent',
      (tester) async {
    final store = LocalCatalogRecordStore.forTesting();
    store.setActiveAccountKey('reports-station-propagation-account');
    await store.ensureLoaded();
    store.upsert(
      stationId: 'station-parent-a',
      formType: 'rainfall',
      values: const {'rainAmount': '3'},
    );
    store.upsert(
      stationId: 'station-parent-b',
      formType: 'rainfall',
      values: const {'rainAmount': '8'},
    );
    expect(await store.flush(), isTrue);

    Widget buildScreen(String stationId) => MaterialApp(
          home: Scaffold(
            body: ObservationReportsScreen(
              initialType: 'الأمطار',
              initialStationId: stationId,
              localStore: store,
            ),
          ),
        );

    await tester.pumpWidget(buildScreen('station-parent-a'));
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('عدد السجلات المطابقة: 1'));
    await tester.tap(find.text('rainfall'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"rainAmount": "3"'), findsOneWidget);
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(buildScreen('station-parent-b'));
    await tester.pumpAndSettle();
    await _scrollUntilVisible(tester, find.text('عدد السجلات المطابقة: 1'));
    await tester.tap(find.text('rainfall'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"rainAmount": "8"'), findsOneWidget);
    expect(find.textContaining('"rainAmount": "3"'), findsNothing);
  });

}
