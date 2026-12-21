import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/climatol/climatol_workspace_screen.dart';

void main() {
  testWidgets('invalid reference IDs are visible and reset clears the local draft',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ClimatolWorkspaceScreen(
            stationId: '11111111-1111-4111-8111-111111111111',
          ),
        ),
      ),
    );
    await tester.pump();

    final references = find.byKey(
      const Key('climatol-reference-station-ids'),
    );
    await tester.enterText(references, 'not-a-uuid');
    await tester.pumpAndSettle();

    final readinessText = find.textContaining(
      'لن تعتبر المسودة جاهزة: معرفات UUID المرجعية غير صالحة',
    );
    expect(find.textContaining('معرّف غير صالح'), findsOneWidget);
    expect(readinessText, findsOneWidget);

    final engineFinder = find.widgetWithText(
      FilledButton,
      'إرسال مهمة التجانس إلى المحرك',
    );
    final engineButton = tester.widget<FilledButton>(engineFinder);
    expect(engineButton.onPressed, isNull);

    final reset = find.byKey(const Key('climatol-reset-job-draft'));
    await tester.tap(reset);
    await tester.pumpAndSettle();

    expect(find.text('إعادة ضبط إعداد المهمة؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'إعادة الضبط'));
    await tester.pumpAndSettle();

    expect(find.textContaining('معرّف غير صالح'), findsNothing);
    expect(
      tester.widget<TextField>(references).controller?.text,
      isEmpty,
    );
  });
}
