import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';
import 'package:metra_mobile/core/auth/metra_local_auth.dart';

void main() {
  testWidgets('does not show password entry before PostgreSQL confirms readiness',
      (tester) async {
    var refreshed = false;
    await tester.pumpWidget(MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: (_) async {},
        localSetupStatus: MetraLocalSetupStatus.fromJson({
          'state': 'administrator_setup_required',
          'canCreateAdministrator': false,
          'authenticationBlockers': ['bootstrap_user_id_not_provisioned'],
          'administratorProvisioningBlockers': [
            'first_admin_provisioning_endpoint_not_implemented',
            'multi_user_password_credential_store_missing',
            'one_time_setup_state_record_missing',
            'initial_authority_scope_not_selected',
            'initial_system_admin_assignment_not_approved',
          ],
          'recommendedAction': 'complete_reviewed_first_admin_provisioning',
        }),
        onLocalStatusRefresh: () async {
          refreshed = true;
        },
      ),
    ));

    expect(find.text('كلمة مرور الدخول المحلي'), findsNothing);
    expect(find.text('تسجيل الدخول'), findsNothing);
    expect(find.text('إعادة فحص حالة التهيئة'), findsOneWidget);
    expect(find.text('ما الذي يمنع تهيئة الحساب الأول؟'), findsOneWidget);
    expect(find.textContaining('لم يُنشأ أو يُربط UUID'), findsOneWidget);
    expect(find.textContaining('لا يوجد بعد مخزن آمن لكلمات مرور عدة مستخدمين'), findsOneWidget);
    expect(find.textContaining('لا توجد صلاحيات عامة تلقائية'), findsOneWidget);

    final refreshButton = find.text('إعادة فحص حالة التهيئة');
    await tester.ensureVisible(refreshButton);
    await tester.pumpAndSettle();
    await tester.tap(refreshButton);
    await tester.pumpAndSettle();

    expect(refreshed, isTrue);
  });

  testWidgets('validates local password length before calling the API',
      (tester) async {
    var signInCalled = false;
    await tester.pumpWidget(MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: (_) async {
          signInCalled = true;
        },
        localSetupStatus: MetraLocalSetupStatus.fromJson({
          'state': 'legacy_auth_configured',
          'canCreateAdministrator': false,
        }),
      ),
    ));

    await tester.enterText(find.byType(TextFormField), 'short');
    await tester.tap(find.text('تسجيل الدخول'));
    await tester.pump();

    expect(find.text('يجب أن تتراوح كلمة مرور الدخول المحلي بين 16 و256 محرفاً.'),
        findsOneWidget);
    expect(signInCalled, isFalse);
  });

  testWidgets('shows password entry only for a verified active bootstrap account',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MetraLoginScreen(
        onLocalSignIn: (_) async {},
        localSetupStatus: MetraLocalSetupStatus.fromJson({
          'state': 'legacy_auth_configured',
          'canCreateAdministrator': false,
          'canSignIn': true,
        }),
      ),
    ));

    expect(find.text('تم التحقق من حساب الدخول المحلي. أدخل كلمة المرور التي أعدّها مسؤول الخادم.'),
        findsOneWidget);
    expect(find.text('كلمة مرور الدخول المحلي'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('إعادة فحص حالة التهيئة'), findsNothing);
    expect(find.text('ما الذي يمنع تهيئة الحساب الأول؟'), findsNothing);
  });
}
