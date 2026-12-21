import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/workspaces/scientific_workspaces_hub_screen.dart';

void main() {
  testWidgets('scientific workspaces hub exposes restored workspaces',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ScientificWorkspacesHubScreen(
          stationId: '11111111-1111-4111-8111-111111111111',
        ),
      ),
    ));

    expect(find.text('أرشيف السجلات الورقية وصور الأجهزة'), findsOneWidget);
    expect(find.text('مختبر الذكاء الاصطناعي'), findsOneWidget);
    expect(find.text('CLIMATOL والتجانس المناخي'), findsOneWidget);
    expect(find.text('إدارة الأجهزة والمعايرة والصيانة'), findsOneWidget);
  });

  testWidgets('CLIMATOL requires a selected station', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ScientificWorkspacesHubScreen()),
    ));

    final climatolTile = find.text('CLIMATOL والتجانس المناخي');
    await tester.ensureVisible(climatolTile);
    await tester.tap(climatolTile);
    await tester.pump();
    expect(
      find.textContaining('اختر محطة من دليل المحطات أولاً'),
      findsOneWidget,
    );
  });
}
