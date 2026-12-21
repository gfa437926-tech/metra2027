import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

void main() {
  testWidgets('required file field blocks submit while secure upload is unavailable',
      (tester) async {
    var submitCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار المرفق الإلزامي',
            fields: const [
              MetraObservationField(
                id: 'recorderChart',
                label: 'صورة مخطط المسجل',
                kind: MetraFieldKind.file,
                required: true,
              ),
            ],
            embedded: true,
            onSubmit: (_) async => submitCount++,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(submitCount, 0);
    expect(
      find.textContaining('رفع المرفق الإلزامي غير متاح في هذه النسخة'),
      findsOneWidget,
    );
    expect(find.textContaining('لم يتم إرسال النموذج'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('groups meteorological fields and displays required field guidance',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'نموذج الرصد الساعي',
            fields: const [
              MetraObservationField(
                id: 'utcTime',
                label: 'التوقيت العالمي UTC',
                kind: MetraFieldKind.time,
                required: true,
              ),
              MetraObservationField(
                id: 'dryTemp',
                label: 'درجة الحرارة الجافة',
                kind: MetraFieldKind.decimal,
                required: true,
                unit: '°C',
              ),
              MetraObservationField(
                id: 'stationPressure',
                label: 'ضغط المحطة',
                kind: MetraFieldKind.decimal,
                unit: 'mbar',
              ),
              MetraObservationField(
                id: 'windSpeed',
                label: 'سرعة الرياح',
                kind: MetraFieldKind.integer,
                unit: 'm/s',
              ),
              MetraObservationField(
                id: 'generalNotes',
                label: 'ملاحظات الراصد',
                kind: MetraFieldKind.multiline,
              ),
            ],
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    expect(find.text('تاريخ ووقت الرصد'), findsOneWidget);
    expect(find.text('الحرارة والرطوبة'), findsOneWidget);
    expect(find.text('الضغط'), findsOneWidget);
    expect(find.text('الرياح'), findsOneWidget);
    expect(find.text('الملاحظات والإقرار'), findsOneWidget);
    expect(find.text('التوقيت العالمي UTC'), findsOneWidget);
    expect(find.text('حقل إلزامي'), findsNWidgets(2));
    expect(find.text('°C'), findsOneWidget);
  });

  testWidgets('required field errors appear in a form-level summary',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MetraObservationForm(
            title: 'اختبار ملخص الأخطاء',
            fields: const [
              MetraObservationField(
                id: 'dryTemp',
                label: 'درجة الحرارة الجافة',
                kind: MetraFieldKind.decimal,
                required: true,
              ),
              MetraObservationField(
                id: 'windSpeed',
                label: 'سرعة الرياح',
                kind: MetraFieldKind.integer,
                required: true,
              ),
            ],
            embedded: true,
            onSubmit: (_) async {},
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('metra-observation-submit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('يوجد 2 حقول تحتاج إلى تصحيح'), findsOneWidget);
  });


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
}
