import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/climatol/climatol_workspace_screen.dart';

void main() {
  testWidgets('invalid reference IDs are visible and reset clears the local draft',
      (tester) async {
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
    await tester.scrollUntilVisible(
      references,
      220,
      scrollable: find.byType(Scrollable).last,
    );
    final referenceScrollable =
        find.ancestor(of: references, matching: find.byType(Scrollable)).first;
    await tester.enterText(references, 'not-a-uuid');
    await tester.pumpAndSettle();

    final readinessText = find.textContaining(
      'لن تعتبر المسودة جاهزة: معرفات UUID المرجعية غير صالحة',
    );
    await tester.scrollUntilVisible(
      readinessText,
      220,
      scrollable: referenceScrollable,
    );
    expect(find.textContaining('معرّف غير صالح'), findsOneWidget);
    expect(readinessText, findsOneWidget);

    final engineButton = tester.widget<FilledButton>(
      find.widgetWithText(
        FilledButton,
        'إرسال مهمة التجانس إلى المحرك',
      ),
    );
    expect(engineButton.onPressed, isNull);

    final reset = find.byKey(const Key('climatol-reset-job-draft'));
    await tester.scrollUntilVisible(
      reset,
      220,
      scrollable: referenceScrollable,
    );
    await tester.tap(reset);
    await tester.pumpAndSettle();

    expect(find.text('إعادة ضبط إعداد المهمة؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'إعادة الضبط'));
    await tester.pumpAndSettle();

    expect(find.textContaining('معرّف غير صالح'), findsNothing);
    await tester.scrollUntilVisible(
      references,
      220,
      scrollable: referenceScrollable,
    );
    expect(
      tester.widget<TextField>(references).controller?.text,
      isEmpty,
    );
  });
}
