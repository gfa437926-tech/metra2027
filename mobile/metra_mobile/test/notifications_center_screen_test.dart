import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:metra_mobile/core/notifications/local_notification_store.dart';
import 'package:metra_mobile/core/preferences/notification_preferences_store.dart';
import 'package:metra_mobile/features/notifications/notifications_center_screen.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalNotificationStore.instance.ensureLoaded();
  });

  setUp(() {
    NotificationPreferencesStore.instance.reset();
  });

  testWidgets('shows offline banner and no synthetic feed rows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NotificationsCenterScreen())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('مركز الإشعارات'), findsOneWidget);
    expect(find.textContaining('مصدر محلي على الجهاز فقط'), findsOneWidget);
    expect(find.text('لا توجد إشعارات'), findsOneWidget);
    expect(
      find.text('تفضيل محلي للجلسة؛ لا يفعّل إشعارات الدفع'),
      findsNWidgets(3),
    );
    // No fake notification body text.
    expect(find.textContaining('بلاغ تجريبي'), findsNothing);
  });

  testWidgets('local preference toggles update the store', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NotificationsCenterScreen())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final obsSwitch = find.widgetWithText(SwitchListTile, 'تنبيهات الرصد');
    expect(obsSwitch, findsOneWidget);
    await tester.tap(obsSwitch);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      NotificationPreferencesStore.instance.current.observationAlerts,
      isTrue,
    );
  });

  testWidgets('bulk actions mark local notifications read and clear with confirmation', (
    tester,
  ) async {
    final store = LocalNotificationStore.instance;
    store.add(
      titleAr: 'إشعار اختبار',
      bodyAr: 'حدث محلي للاختبار',
      category: 'system',
      sourceKey: 'notifications-center-bulk-actions-test',
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NotificationsCenterScreen())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(store.unreadCount, 1);
    await tester.tap(find.text('تعيين الكل كمقروء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(store.unreadCount, 0);

    await tester.tap(find.text('مسح الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('مسح الإشعارات المحلية؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'مسح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(store.items, isEmpty);
  });

  testWidgets('filter chips change empty-state copy without inventing rows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: NotificationsCenterScreen())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('غير مقروء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('لا يوجد غير مقروء'), findsOneWidget);

    await tester.tap(find.text('مقروء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('لا يوجد مقروء'), findsOneWidget);
  });

  testWidgets(
    'clear confirmation cannot delete notifications after active account changes',
    (tester) async {
      final store = LocalNotificationStore.instance;
      const accountA = 'account-a-notification-scope';
      const accountB = 'account-b-notification-scope';
      store.setActiveAccountKey(accountA);
      store.clearAll();
      store.add(
        titleAr: 'إشعار الحساب الأول',
        bodyAr: 'يبقى ضمن الحساب الأول',
        category: 'system',
        sourceKey: 'clear-scope-account-a',
      );

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: NotificationsCenterScreen())),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.text('مسح الإشعارات'));
      await tester.pumpAndSettle();
      expect(find.text('مسح الإشعارات المحلية؟'), findsOneWidget);

      store.setActiveAccountKey(accountB);
      store.add(
        titleAr: 'إشعار الحساب الثاني',
        bodyAr: 'يجب ألا يُمسح',
        category: 'system',
        sourceKey: 'clear-scope-account-b',
      );
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'مسح'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(store.items.map((item) => item.titleAr), contains('إشعار الحساب الثاني'));
      store.setActiveAccountKey(accountA);
      expect(store.items.map((item) => item.titleAr), contains('إشعار الحساب الأول'));

      store.clearAll();
      store.setActiveAccountKey(accountB);
      store.clearAll();
      store.setActiveAccountKey(null);
    },
  );

}
