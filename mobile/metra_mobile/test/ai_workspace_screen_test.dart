import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/ai/ai_workspace_screen.dart';

void main() {
  testWidgets('AI workspace shows dataset, training and governance sections',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: AiWorkspaceScreen()),
    ));

    expect(find.text('مختبر الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('لا توجد مجموعات بيانات محمّلة'), findsOneWidget);

    await tester.tap(find.text('التقسيم والتدريب'));
    await tester.pumpAndSettle();
    expect(find.text('إعداد تجربة تدريب'), findsOneWidget);
    expect(find.textContaining('لا يوجد تدريب أو OCR أو نشر فعلي'), findsOneWidget);
  });
}
