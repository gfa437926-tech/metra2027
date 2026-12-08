import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/catalog/observation_field_catalogs.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

void main() {

  testWidgets('IT problem field choices follow the selected bulletin', (tester) async {
    final fields = <MetraObservationField>[
      const MetraObservationField(
        id: 'bulletinType',
        label: 'نوع النشرة',
        kind: MetraFieldKind.choice,
        required: true,
        choices: ['ساعي سينوب', 'يومي مناخي'],
      ),
      const MetraObservationField(
        id: 'problemField',
        label: 'الحقل الذي به المشكلة',
        kind: MetraFieldKind.choice,
        required: true,
        visibleWhenField: 'bulletinType',
        visibleWhenValues: ['ساعي سينوب', 'يومي مناخي'],
        choicesByDependency: {
          'ساعي سينوب': ['الرطوبة النسبية %', 'درجة الحرارة الجافة'],
          'يومي مناخي': ['يوم الرصد', 'الهطول لأقرب عشر مم'],
        },
      ),
    ];
    Map<String, Object?>? latest;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MetraObservationForm(
          title: 'اختبار حقول النشرات',
          fields: fields,
          initialValues: const {'bulletinType': 'ساعي سينوب'},
          embedded: true,
          onValuesChanged: (values) => latest = values,
          onSubmit: (_) async {},
        ),
      ),
    ));
    expect(find.text('الحقل الذي به المشكلة'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('يومي مناخي').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    expect(find.text('الهطول لأقرب عشر مم'), findsOneWidget);
    expect(find.text('الرطوبة النسبية %'), findsNothing);
    expect(latest, isNotNull);
    expect(latest!.containsKey('problemField'), isFalse);
  });


  testWidgets('catalogue form renders only the selected conditional branch',
      (tester) async {
    final fields = <MetraObservationField>[
      MetraObservationField(
        id: 'reportMode',
        label: 'نوع البلاغ',
        kind: MetraFieldKind.choice,
        required: true,
        choices: ['بلاغ عطل جهاز', 'بلاغ عطل قياس يدوي'],
      ),
      MetraObservationField(
        id: 'deviceType',
        label: 'نوع الجهاز',
        kind: MetraFieldKind.text,
        visibleWhenField: 'reportMode',
        visibleWhenValues: ['بلاغ عطل جهاز'],
      ),
      MetraObservationField(
        id: 'manualType',
        label: 'نوع المقياس اليدوي',
        kind: MetraFieldKind.text,
        visibleWhenField: 'reportMode',
        visibleWhenValues: ['بلاغ عطل قياس يدوي'],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الفروع',
            fields: fields,
            initialValues: const {'reportMode': 'بلاغ عطل جهاز'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('نوع الجهاز'), findsOneWidget);
    expect(find.text('نوع المقياس اليدوي'), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل قياس يدوي').last);
    await tester.pumpAndSettle();

    expect(find.text('نوع الجهاز'), findsNothing);
    expect(find.text('نوع المقياس اليدوي'), findsOneWidget);
  });

  testWidgets('hidden conditional values are excluded from drafts and submit',
      (tester) async {
    final fields = <MetraObservationField>[
      MetraObservationField(
        id: 'reportMode',
        label: 'نوع البلاغ',
        kind: MetraFieldKind.choice,
        required: true,
        choices: ['بلاغ عطل جهاز', 'بلاغ عطل قياس يدوي'],
      ),
      MetraObservationField(
        id: 'deviceType',
        label: 'نوع الجهاز',
        visibleWhenField: 'reportMode',
        visibleWhenValues: ['بلاغ عطل جهاز'],
      ),
      MetraObservationField(
        id: 'manualType',
        label: 'نوع المقياس اليدوي',
        visibleWhenField: 'reportMode',
        visibleWhenValues: ['بلاغ عطل قياس يدوي'],
      ),
    ];
    Map<String, Object?>? latestDraft;
    Map<String, Object?>? submitted;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الفروع',
            fields: fields,
            initialValues: const {
              'reportMode': 'بلاغ عطل جهاز',
              'deviceType': 'مقياس حرارة',
              'manualType': 'مقياس مطر قديم',
            },
            embedded: true,
            onValuesChanged: (values) => latestDraft = values,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بلاغ عطل قياس يدوي').last);
    await tester.pumpAndSettle();

    expect(latestDraft, isNotNull);
    expect(latestDraft, containsPair('reportMode', 'بلاغ عطل قياس يدوي'));
    expect(latestDraft!.containsKey('deviceType'), isFalse);
    expect(latestDraft, containsPair('manualType', 'مقياس مطر قديم'));

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(submitted, isNotNull);
    expect(submitted!.containsKey('deviceType'), isFalse);
    expect(submitted, containsPair('manualType', 'مقياس مطر قديم'));
  });

  testWidgets('partial numeric input does not crash draft collection',
      (tester) async {
    Object? latestValue;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الإدخال الرقمي',
            fields: const [
              MetraObservationField(
                id: 'amount',
                label: 'الكمية',
                kind: MetraFieldKind.decimal,
                required: true,
              ),
            ],
            embedded: true,
            onValuesChanged: (values) => latestValue = values['amount'],
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), '-');
    await tester.pump();

    expect(latestValue, '-');
    expect(tester.takeException(), isNull);
  });

  testWidgets('minimum text length is validated before submit', (tester) async {
    Map<String, Object?>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الحد الأدنى',
            fields: const [
              MetraObservationField(
                id: 'description',
                label: 'وصف المشكلة',
                required: true,
                minLength: 10,
              ),
            ],
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), 'قصير');
    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(find.text('الحد الأدنى 10 محرف'), findsOneWidget);
    expect(submitted, isNull);
  });

  testWidgets('unknown conditional dependency hides the field safely',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الاعتماد',
            fields: const [
              MetraObservationField(
                id: 'orphan',
                label: 'حقل بلا اعتماد',
                visibleWhenField: 'missingController',
                visibleWhenValues: ['yes'],
              ),
            ],
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('حقل بلا اعتماد'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a fail-closed explanation when a dependent choice list is missing',
      (tester) async {
    Map<String, Object?>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الخيارات غير المعرفة',
            fields: const [
              MetraObservationField(
                id: 'bulletinType',
                label: 'نوع النشرة',
                kind: MetraFieldKind.choice,
                required: true,
                choices: ['ساعي سينوب', 'ساعي مناخي'],
              ),
              MetraObservationField(
                id: 'problemField',
                label: 'الحقل الذي به المشكلة',
                kind: MetraFieldKind.choice,
                required: true,
                visibleWhenField: 'bulletinType',
                visibleWhenValues: ['ساعي سينوب', 'ساعي مناخي'],
                choicesByDependency: {
                  'ساعي سينوب': ['الرطوبة النسبية %'],
                },
              ),
            ],
            initialValues: const {'bulletinType': 'ساعي مناخي'},
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    expect(
      find.text('لا توجد خيارات موثقة لهذا الحقل؛ لا يمكن إدخال قيمة غير معتمدة.'),
      findsOneWidget,
    );
    final problemField = tester.widget<DropdownButtonFormField<String>>(
      find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'الحقل الذي به المشكلة',
      ),
    );
    expect(problemField.onChanged, isNull);

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(submitted, isNull);
  });


  testWidgets('IT reporter phone must match the legacy 09XXXXXXXX format',
      (tester) async {
    Map<String, Object?>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار رقم الهاتف',
            fields: const [
              MetraObservationField(
                id: 'reporterPhone',
                label: 'رقم الهاتف للتواصل',
                kind: MetraFieldKind.phone,
                required: true,
              ),
            ],
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), '091234567');
    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('أدخل رقم هاتف من 10 أرقام يبدأ بـ 09'), findsOneWidget);
    expect(submitted, isNull);

    await tester.enterText(find.byType(TextFormField), '0912345678');
    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(submitted, containsPair('reporterPhone', '0912345678'));
  });


  testWidgets('real IT catalogue exposes the unsupported hourly-climate mapping safely',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'بلاغ عطل تقنية المعلومات',
            fields: ObservationFieldCatalogs.faultit,
            initialValues: const {'bulletinType': 'ساعي مناخي'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('الحقل الذي به المشكلة'), findsOneWidget);
    expect(
      find.text('لا توجد خيارات موثقة لهذا الحقل؛ لا يمكن إدخال قيمة غير معتمدة.'),
      findsOneWidget,
    );
    final problemField = tester.widget<DropdownButtonFormField<String>>(
      find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'الحقل الذي به المشكلة',
      ),
    );
    expect(problemField.onChanged, isNull);
    expect(tester.takeException(), isNull);
  });


  testWidgets('IT fault value range rejects a maximum below the minimum',
      (tester) async {
    Map<String, Object?>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار حدود قيمة الحقل',
            fields: const [
              MetraObservationField(
                id: 'problemType',
                label: 'نوع المشكلة',
                kind: MetraFieldKind.choice,
                required: true,
                choices: ['قيمة الحقل'],
              ),
              MetraObservationField(
                id: 'minValue',
                label: 'الحد الأدنى للحقل',
                kind: MetraFieldKind.decimal,
                required: true,
                visibleWhenField: 'problemType',
                visibleWhenValues: ['قيمة الحقل'],
              ),
              MetraObservationField(
                id: 'maxValue',
                label: 'الحد الأعلى للحقل',
                kind: MetraFieldKind.decimal,
                required: true,
                visibleWhenField: 'problemType',
                visibleWhenValues: ['قيمة الحقل'],
              ),
            ],
            initialValues: const {
              'problemType': 'قيمة الحقل',
              'minValue': '20',
              'maxValue': '10',
            },
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(find.text('يجب ألا يقل الحد الأعلى عن الحد الأدنى'), findsOneWidget);
    expect(submitted, isNull);
  });


  testWidgets('daily maximum temperature cannot be below its minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار درجات الحرارة اليومية',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-DAILY-005',
                id: 'minTemp',
                label: 'درجة الحرارة الصغرى',
                kind: MetraFieldKind.decimal,
                required: true,
              ),
              MetraObservationField(
                catalogId: 'FLD-DAILY-006',
                id: 'maxTemp',
                label: 'درجة الحرارة العظمى',
                kind: MetraFieldKind.decimal,
                required: true,
              ),
            ],
            initialValues: const {'minTemp': '18', 'maxTemp': '17'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا تقل الحرارة العظمى عن الحرارة الصغرى'), findsOneWidget);
  });

  testWidgets('daily maximum humidity cannot be below its minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الرطوبة اليومية',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-DAILY-029',
                id: 'minHumidity',
                label: 'الرطوبة الصغرى',
                kind: MetraFieldKind.integer,
                required: true,
              ),
              MetraObservationField(
                catalogId: 'FLD-DAILY-027',
                id: 'maxHumidity',
                label: 'الرطوبة العظمى',
                kind: MetraFieldKind.integer,
                required: true,
              ),
            ],
            initialValues: const {'minHumidity': '75', 'maxHumidity': '70'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا تقل الرطوبة العظمى عن الرطوبة الصغرى'), findsOneWidget);
  });


  testWidgets('agricultural maximum air temperature cannot be below minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار حرارة الهواء الزراعية',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-004',
                id: 'minAirTemp',
                label: 'درجة حرارة الهواء الصغرى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-003',
                id: 'maxAirTemp',
                label: 'درجة حرارة الهواء العظمى',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {'minAirTemp': '12', 'maxAirTemp': '10'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا تقل حرارة الهواء العظمى عن حرارة الهواء الصغرى'), findsOneWidget);
  });

  testWidgets('agricultural average humidity cannot be below minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الرطوبة الزراعية',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-009',
                id: 'minHumidity',
                label: 'الرطوبة النسبية الصغرى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-008',
                id: 'avgHumidity',
                label: 'متوسط الرطوبة النسبية',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {'minHumidity': '60', 'avgHumidity': '55'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا يقل متوسط الرطوبة عن الرطوبة الصغرى'), findsOneWidget);
  });

  testWidgets('agricultural maximum soil surface temperature cannot be below minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار حرارة سطح التربة',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-007',
                id: 'minSoilSurfaceTemp',
                label: 'درجة حرارة سطح التربة الصغرى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-006',
                id: 'maxSoilSurfaceTemp',
                label: 'درجة حرارة سطح التربة العظمى',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {
              'minSoilSurfaceTemp': '14',
              'maxSoilSurfaceTemp': '13',
            },
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا تقل حرارة سطح التربة العظمى عن حرارة سطح التربة الصغرى'), findsOneWidget);
  });


  testWidgets('agricultural average air temperature cannot exceed maximum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار متوسط حرارة الهواء',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-004',
                id: 'minAirTemp',
                label: 'درجة حرارة الهواء الصغرى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-003',
                id: 'maxAirTemp',
                label: 'درجة حرارة الهواء العظمى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-002',
                id: 'avgAirTemp',
                label: 'متوسط درجة حرارة الهواء',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {
              'minAirTemp': '10',
              'maxAirTemp': '20',
              'avgAirTemp': '21',
            },
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا يزيد متوسط حرارة الهواء عن الحرارة العظمى'), findsOneWidget);
  });


  testWidgets('agricultural average air temperature cannot be below minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الحد الأدنى لمتوسط حرارة الهواء',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-004',
                id: 'minAirTemp',
                label: 'درجة حرارة الهواء الصغرى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-003',
                id: 'maxAirTemp',
                label: 'درجة حرارة الهواء العظمى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-002',
                id: 'avgAirTemp',
                label: 'متوسط درجة حرارة الهواء',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {
              'minAirTemp': '10',
              'maxAirTemp': '20',
              'avgAirTemp': '9',
            },
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('يجب ألا يقل متوسط حرارة الهواء عن الحرارة الصغرى'),
      findsOneWidget,
    );
  });


  testWidgets('agricultural average actual vapour pressure cannot be below minimum',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار ضغط البخار الفعلي',
            fields: const [
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-011',
                id: 'minEsE',
                label: 'ضغط البخار الفعلي الأدنى',
                kind: MetraFieldKind.decimal,
              ),
              MetraObservationField(
                catalogId: 'FLD-AGRICULTURAL-010',
                id: 'avgEsE',
                label: 'متوسط ضغط البخار الفعلي',
                kind: MetraFieldKind.decimal,
              ),
            ],
            initialValues: const {'minEsE': '8.2', 'avgEsE': '7.9'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('يجب ألا يقل متوسط ضغط البخار الفعلي عن ضغط البخار الفعلي الأدنى'), findsOneWidget);
  });


  testWidgets('explains dependent choices when the controller is not configured',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار اعتماد غير مكتمل',
            fields: const [
              MetraObservationField(
                id: 'dependent',
                label: 'خيار تابع',
                kind: MetraFieldKind.choice,
                choicesByDependency: {'known-parent': ['option-a']},
              ),
            ],
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(
      find.text('لا توجد خيارات موثقة لهذا الحقل؛ لا يمكن إدخال قيمة غير معتمدة.'),
      findsOneWidget,
    );
    final dependent = tester.widget<DropdownButtonFormField<String>>(
      find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'خيار تابع',
      ),
    );
    expect(dependent.onChanged, isNull);
    expect(tester.takeException(), isNull);
  });


  testWidgets('empty choice catalogue stays a disabled dropdown', (tester) async {
    Map<String, Object?>? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار قائمة بلا خيارات',
            fields: const [
              MetraObservationField(
                id: 'unmappedChoice',
                label: 'اختيار غير موثق',
                kind: MetraFieldKind.choice,
                required: true,
              ),
            ],
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    expect(
      find.text('لا توجد خيارات موثقة لهذا الحقل؛ لا يمكن إدخال قيمة غير معتمدة.'),
      findsOneWidget,
    );
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    final dropdown = tester.widget<DropdownButtonFormField<String>>(
      find.byType(DropdownButtonFormField<String>),
    );
    expect(dropdown.onChanged, isNull);

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(submitted, isNull);
    expect(tester.takeException(), isNull);
  });


  test('agricultural numeric bounds match the legacy validation rules', () {
    final fields = {
      for (final field in ObservationFieldCatalogs.agricultural)
        field.id: field,
    };

    const temperatureFields = [
      'avgAirTemp',
      'maxAirTemp',
      'minAirTemp',
      'minTemp2m',
      'maxSoilSurfaceTemp',
      'minSoilSurfaceTemp',
      'avgSoilTemp5cm',
      'avgSoilTemp10cm',
      'avgSoilTemp20cm',
      'avgSoilTemp50cm',
      'fieldSoilTemp5cm',
      'fieldSoilTemp10cm',
    ];
    for (final id in temperatureFields) {
      expect(fields[id]?.minimum, -20, reason: id);
      expect(fields[id]?.maximum, 60, reason: id);
    }

    const expectedBounds = {
      'avgEsE': [0, 99.9],
      'minEsE': [0, 99.9],
      'sunshineHours': [0, 12],
      'classAEvaporation': [0, 99.9],
      'avgWindSpeed2m': [0, 36],
      'logEvaporation': [0, 99.9],
      'totalCloudCover': [0, 8],
      'lowCloudCover': [0, 8],
      'precipitation': [0, 999.9],
      'maxWindSpeed': [0, 36],
    };
    for (final entry in expectedBounds.entries) {
      expect(fields[entry.key]?.minimum, entry.value[0], reason: entry.key);
      expect(fields[entry.key]?.maximum, entry.value[1], reason: entry.key);
    }
  });

  testWidgets('agricultural fields reject values outside legacy numeric bounds',
      (tester) async {
    const cases = [
      ('avgAirTemp', '61', 'القيمة أكبر من الحد الأقصى (60)'),
      ('maxSoilSurfaceTemp', '-21', 'القيمة أقل من الحد الأدنى (-20)'),
      ('avgEsE', '100', 'القيمة أكبر من الحد الأقصى (99.9)'),
      ('sunshineHours', '12.1', 'القيمة أكبر من الحد الأقصى (12)'),
      ('precipitation', '1000', 'القيمة أكبر من الحد الأقصى (999.9)'),
      ('maxWindSpeed', '36.1', 'القيمة أكبر من الحد الأقصى (36)'),
    ];

    final catalog = {
      for (final field in ObservationFieldCatalogs.agricultural)
        field.id: field,
    };
    for (final (fieldId, value, expectedError) in cases) {
      final field = catalog[fieldId]!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MetraObservationForm(
              key: ValueKey('agricultural-bound-$fieldId'),
              title: 'اختبار حدود الحقول الزراعية',
              fields: [field],
              initialValues: {fieldId: value},
              embedded: true,
              onSubmit: (_) async {},
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pumpAndSettle();
      expect(find.text(expectedError), findsOneWidget, reason: fieldId);
    }
  });


  test('hourly conditional fields follow the server UTC-hour rules', () {
    final fields = {
      for (final field in ObservationFieldCatalogs.hourly) field.id: field,
    };
    const synopticHours = ['00', '03', '06', '09', '12', '15', '18', '21'];
    const precipitationHours = ['00', '06', '12', '18'];

    for (final id in ['pressureSlope', 'pressureShape', 'pastWeather']) {
      expect(fields[id]?.required, isTrue, reason: id);
      expect(fields[id]?.visibleWhenField, 'utcTime', reason: id);
      expect(fields[id]?.visibleWhenValues, synopticHours, reason: id);
    }
    final precipitation = fields['precipitationAmount']!;
    expect(precipitation.required, isTrue);
    expect(precipitation.visibleWhenField, 'utcTime');
    expect(precipitation.visibleWhenValues, precipitationHours);
    expect(precipitation.minimum, 0);
    expect(precipitation.maximum, 999.9);
  });

  testWidgets('hourly conditional fields are hidden outside their UTC windows',
      (tester) async {
    final conditionalIds = {
      'utcTime',
      'pressureSlope',
      'pressureShape',
      'pastWeather',
      'precipitationAmount',
    };
    final fields = ObservationFieldCatalogs.hourly
        .where((field) => conditionalIds.contains(field.id))
        .toList();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            key: const ValueKey('hourly-non-synoptic'),
            title: 'اختبار الرصد الساعي',
            fields: fields,
            initialValues: const {'utcTime': '01'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('ميل الضغط'), findsNothing);
    expect(find.text('شكل الضغط'), findsNothing);
    expect(find.text('الطقس الغابر'), findsNothing);
    expect(find.text('كمية الهطول'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            key: const ValueKey('hourly-synoptic-six'),
            title: 'اختبار الرصد الساعي',
            fields: fields,
            initialValues: const {'utcTime': '06'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('ميل الضغط'), findsOneWidget);
    expect(find.text('شكل الضغط'), findsOneWidget);
    expect(find.text('الطقس الغابر'), findsOneWidget);
    expect(find.text('كمية الهطول'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            key: const ValueKey('hourly-synoptic-three'),
            title: 'اختبار الرصد الساعي',
            fields: fields,
            initialValues: const {'utcTime': '03'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('ميل الضغط'), findsOneWidget);
    expect(find.text('شكل الضغط'), findsOneWidget);
    expect(find.text('الطقس الغابر'), findsOneWidget);
    expect(find.text('كمية الهطول'), findsNothing);
  });

  testWidgets('hourly hidden conditional fields are omitted from submitted values',
      (tester) async {
    Map<String, Object?>? submitted;
    final conditionalIds = {
      'utcTime',
      'pressureSlope',
      'pressureShape',
      'pastWeather',
      'precipitationAmount',
    };
    final fields = ObservationFieldCatalogs.hourly
        .where((field) => conditionalIds.contains(field.id))
        .toList();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار حفظ الرصد الساعي',
            fields: fields,
            initialValues: const {
              'utcTime': '01',
              'pressureSlope': '2.3',
              'pressureShape': '5',
              'pastWeather': '0',
              'precipitationAmount': '001.0',
            },
            embedded: true,
            onSubmit: (values) async => submitted = values,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(submitted, isNotNull);
    expect(submitted, containsPair('utcTime', '01'));
    expect(submitted!.containsKey('pressureSlope'), isFalse);
    expect(submitted!.containsKey('pressureShape'), isFalse);
    expect(submitted!.containsKey('pastWeather'), isFalse);
    expect(submitted!.containsKey('precipitationAmount'), isFalse);
  });

  testWidgets('hourly conditional fields become required only when visible',
      (tester) async {
    final conditionalIds = {
      'utcTime',
      'pressureSlope',
      'pressureShape',
      'pastWeather',
      'precipitationAmount',
    };
    final fields = ObservationFieldCatalogs.hourly
        .where((field) => conditionalIds.contains(field.id))
        .toList();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار الحقول الشرطية',
            fields: fields,
            initialValues: const {'utcTime': '06'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();
    expect(find.text('هذا الحقل مطلوب'), findsNWidgets(4));
  });


  testWidgets('hiding a dependent hourly field clears its previous value',
      (tester) async {
    final fields = [
      const MetraObservationField(
        id: 'utcTime',
        label: 'التوقيت العالمي UTC',
        kind: MetraFieldKind.choice,
        required: true,
        choices: ['01', '06'],
      ),
      const MetraObservationField(
        id: 'pressureSlope',
        label: 'ميل الضغط',
        kind: MetraFieldKind.decimal,
        required: true,
        visibleWhenField: 'utcTime',
        visibleWhenValues: ['06'],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار مسح الحقول الشرطية',
            fields: fields,
            initialValues: const {'utcTime': '06', 'pressureSlope': '2.3'},
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    TextFormField pressureField() => tester.widget<TextFormField>(
          find.byWidgetPredicate(
            (widget) =>
                widget is TextFormField &&
                widget.decoration?.labelText == 'ميل الضغط',
          ),
        );

    expect(pressureField().controller?.text, '2.3');

    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'التوقيت العالمي UTC',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('01').last);
    await tester.pumpAndSettle();
    expect(find.text('ميل الضغط'), findsNothing);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'التوقيت العالمي UTC',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('06').last);
    await tester.pumpAndSettle();

    expect(find.text('ميل الضغط'), findsOneWidget);
    expect(pressureField().controller?.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

}
