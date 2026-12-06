import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/notifications/local_notification_store.dart';
import 'package:metra_mobile/core/security/metra_local_secure_store.dart';

class _MemorySecureBackend implements MetraLocalSecureBackend {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('separate stores merge concurrent notifications without lost updates',
      () async {
    final backend = _MemorySecureBackend();
    final first = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final second = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');

    await Future.wait([first.ensureLoaded(), second.ensureLoaded()]);
    first.add(
      titleAr: 'إشعار الحساب الأول',
      bodyAr: 'رصد جديد',
      category: 'observation',
    );
    second.add(
      titleAr: 'إشعار الحساب الثاني',
      bodyAr: 'مراجعة جديدة',
      category: 'review',
    );
    await Future.wait([first.flushForTesting(), second.flushForTesting()]);

    final rows = jsonDecode(
      backend.values['metra2027.local_notifications.v1']!,
    ) as List;
    final restoredA = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final restoredB = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');
    await Future.wait([restoredA.ensureLoaded(), restoredB.ensureLoaded()]);

    expect(rows, hasLength(2));
    expect(restoredA.items, hasLength(1));
    expect(restoredB.items, hasLength(1));
  });

  test('account clear removes only its rows and keeps concurrent other-account additions',
      () async {
    final backend = _MemorySecureBackend();
    final first = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final second = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');
    await Future.wait([first.ensureLoaded(), second.ensureLoaded()]);

    first.add(
      titleAr: 'إشعار للحذف',
      bodyAr: 'خاص بالحساب الأول',
      category: 'system',
    );
    await first.flushForTesting();
    second.add(
      titleAr: 'إشعار للاحتفاظ',
      bodyAr: 'خاص بالحساب الثاني',
      category: 'system',
    );
    first.clearAll();
    await Future.wait([first.flushForTesting(), second.flushForTesting()]);

    final rows = (jsonDecode(
      backend.values['metra2027.local_notifications.v1']!,
    ) as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    expect(rows, hasLength(1));
    expect(rows.single['accountKey'], 'account-b');
    expect(rows.single['titleAr'], 'إشعار للاحتفاظ');
  });

  test('overflow eviction is persisted and does not resurrect old notifications',
      () async {
    final backend = _MemorySecureBackend();
    final store = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();

    for (var i = 0; i < 101; i++) {
      store.add(
        titleAr: 'إشعار $i',
        bodyAr: 'محتوى $i',
        category: 'system',
      );
    }
    await store.flushForTesting();

    final rows = jsonDecode(
      backend.values['metra2027.local_notifications.v1']!,
    ) as List;
    expect(rows, hasLength(100));
    expect(
      rows.map((row) => (row as Map)['titleAr']),
      isNot(contains('إشعار 0')),
    );

    final restored = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await restored.ensureLoaded();
    expect(restored.items, hasLength(100));
    expect(restored.items.any((item) => item.titleAr == 'إشعار 0'), isFalse);
  });
  test('malformed notification snapshot is preserved and never overwritten', () async {
    final backend = _MemorySecureBackend()
      ..values['metra2027.local_notifications.v1'] = '{invalid-json';
    final store = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');

    await store.ensureLoaded();
    store.add(
      titleAr: 'إشعار جديد',
      bodyAr: 'لا يجوز استبدال اللقطة التالفة',
      category: 'system',
    );
    await store.flushForTesting();

    expect(store.lastPersistError, isNotNull);
    expect(
      backend.values['metra2027.local_notifications.v1'],
      '{invalid-json',
    );
  });

}
