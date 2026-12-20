import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';
import 'package:metra_mobile/core/auth/metra_local_auth.dart';

void main() {
  testWidgets('does not show local password entry before PostgreSQL confirms readiness',
      (tester) async {
    var refreshed = false;
    await tester.pumpWidget(MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: (_) async {},
        localSetupStatus: MetraLocalSetupStatus.fromJson({
          'state': 'administrator_setup_required',
          'canCreateAdministrator': false,
        }),
        onLocalStatusRefresh: () async {
          refreshed = true;
        },
      ),
    ));

    expect(find.text('كلمة مرور الدخول المحلي'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsNothing);
    expect(find.text('إعادة فحص حالة التهيئة'), findsOneWidget);

    await tester.tap(find.text('إعادة فحص حالة التهيئة'));
    await tester.pump();

    expect(refreshed, isTrue);
  });

  testWidgets('shows local password entry only for a verified active bootstrap account',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: (_) async {},
        localSetupStatus: MetraLocalSetupStatus.fromJson({
          'state': 'legacy_auth_configured',
          'canCreateAdministrator': false,
        }),
      ),
    ));

    expect(find.text('تم التحقق من حساب الدخول المحلي. أدخل كلمة المرور التي أعدّها مسؤول الخادم.'),
        findsOneWidget);
    expect(find.text('كلمة مرور الدخول المحلي'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('إعادة فحص حالة التهيئة'), findsNothing);
  });
}
