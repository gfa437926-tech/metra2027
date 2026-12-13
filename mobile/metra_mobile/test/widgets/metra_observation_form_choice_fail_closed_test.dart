import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/widgets/metra_observation_form.dart';

void main() {
  testWidgets(
    'choice field without an approved catalogue never becomes free text',
    (tester) async {
      var submitted = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 600,
              child: MetraObservationForm(
                title: 'اختبار قائمة مغلقة',
                embedded: true,
                fields: const [
                  MetraObservationField(
                    id: 'unconfiguredChoice',
                    label: 'اختيار غير مهيأ',
                    kind: MetraFieldKind.choice,
                    required: true,
                  ),
                ],
                onSubmit: (_) async {
                  submitted = true;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('لا توجد خيارات معتمدة لهذا الحقل حالياً'), findsOneWidget);

      await tester.tap(find.byKey(const Key('metra-observation-submit')));
      await tester.pump();

      expect(submitted, isFalse);
      expect(find.text('هذا الحقل مطلوب'), findsOneWidget);
    },
  );
}
