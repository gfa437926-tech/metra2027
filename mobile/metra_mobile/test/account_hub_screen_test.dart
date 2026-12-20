import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/account/account_hub_screen.dart';

void main() {
  testWidgets('shows account identity and keeps unsupported password change disabled', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AccountHubScreen(userEmail: 'operator@metra.example'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('الحساب الشخصي'), findsOneWidget);
    expect(find.text('operator@metra.example'), findsOneWidget);
    expect(find.text('تغيير كلمة المرور'), findsOneWidget);
    expect(
      find.textContaining('لم يتم توصيل واجهة .NET المعتمدة'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('local account explains that password is managed by the server', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AccountHubScreen(
            userEmail: null,
            userId: 'local-bootstrap-account-id',
            localAuthMode: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('معرّف الحساب (UUID)'), findsOneWidget);
    expect(find.text('local-bootstrap-account-id'), findsOneWidget);
    expect(
      find.textContaining('تُدار كلمة مرور الدخول المحلي من إعدادات الخادم الآمنة'),
      findsOneWidget,
    );
    expect(find.text('تحديث كلمة المرور'), findsNothing);
  });
}
