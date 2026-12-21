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
    final setupList = find.descendant(
      of: find.byKey(const ValueKey('climatol-setup-list')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      references,
      220,
      scrollable: setupList,
    );
    await tester.enterText(references, 'not-a-uuid');
    await tester.pumpAndSettle();

    final readinessText = find.textContaining(
      'لن تعتبر المسودة جاهزة: معرفات UUID المرجعية غير صالحة',
    );
    await tester.scrollUntilVisible(
      readinessText,
      220,
      scrollable: setupList,
    );
    expect(find.textContaining('معرّف غير صالح'), findsOneWidget);
    expect(readinessText, findsOneWidget);

    final engineFinder = find.widgetWithText(
      FilledButton,
      'إرسال مهمة التجانس إلى المحرك',
    );
    await tester.scrollUntilVisible(
      engineFinder,
      220,
      scrollable: setupList,
    );
    final engineButton = tester.widget<FilledButton>(engineFinder);
    expect(engineButton.onPressed, isNull);

    final reset = find.byKey(const Key('climatol-reset-job-draft'));
    await tester.scrollUntilVisible(
      reset,
      220,
      scrollable: setupList,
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
      scrollable: setupList,
    );
    expect(
      tester.widget<TextField>(references).controller?.text,
      isEmpty,
    );
  });
}
