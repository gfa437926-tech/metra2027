import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:metra_mobile/features/settings/system_settings_screen.dart';
import 'package:metra_mobile/api_config.dart';

void main() {
  testWidgets(
    'system settings shows account, version, and connection sections',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemSettingsScreen(
              userEmail: 'operator@metra.example',
              onSignOut: () async {},
            ),
          ),
        ),
      );
      await tester.pump();

      // Page title is in-body (no nested AppBar under MetraHome shell).
      expect(find.text('إعدادات النظام والحساب'), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('operator@metra.example'), findsOneWidget);
      expect(find.textContaining('إصدار التطبيق'), findsOneWidget);
      expect(find.text(SystemSettingsScreen.appVersionLabel), findsOneWidget);
      expect(SystemSettingsScreen.appVersionLabel, '0.2.1+3');
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.textContaining('اتصال واجهة البرمجة'), findsOneWidget);
      if (ApiConfig.isConfigured) {
        expect(
          find.textContaining('عنوان صالح في إعدادات البناء'),
          findsOneWidget,
        );
      } else {
        expect(
          find.textContaining('غير مضبوط — مرّر --dart-define=METRA_API_BASE_URL'),
          findsOneWidget,
        );
      }
      expect(find.textContaining('موفر قاعدة البيانات'), findsOneWidget);
      expect(find.textContaining('Supabase'), findsNothing);
      expect(find.textContaining('حماية الجلسة'), findsOneWidget);
      expect(find.textContaining('التخزين الآمن للجهاز'), findsOneWidget);

      // ListView builds children lazily; scroll to the sign-out action first.
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(find.text('تسجيل الخروج'), findsOneWidget);
    },
  );

  testWidgets('system settings handles missing email safely', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SystemSettingsScreen(
            userEmail: null,
            userId: 'settings-local-account-id',
            onSignOut: null,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('معرّف الحساب (UUID)'), findsOneWidget);
    expect(find.text('settings-local-account-id'), findsOneWidget);
    // Sign-out is below the fold in the lazy ListView.
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    final logout = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'تسجيل الخروج'),
    );
    expect(logout.onPressed, isNull);
  });

  testWidgets('sign out asks for confirmation before calling callback', (
    tester,
  ) async {
    var signedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SystemSettingsScreen(
            userEmail: 'operator@metra.example',
            onSignOut: () async {
              signedOut = true;
            },
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(find.text('تأكيد تسجيل الخروج'), findsOneWidget);
    expect(signedOut, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الخروج').last);
    await tester.pumpAndSettle();
    expect(signedOut, isTrue);
  });
}
