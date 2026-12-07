import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  SharedPreferences.setMockInitialValues({});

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

  test('source deduplication is account-scoped and generated IDs are unique', () async {
    final backend = _MemorySecureBackend();
    final accountA = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    final accountB = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-b');
    await Future.wait([accountA.ensureLoaded(), accountB.ensureLoaded()]);

    accountA.add(
      titleAr: 'حدث الحساب الأول',
      bodyAr: 'مصدر مشترك',
      category: 'observation',
      sourceKey: 'station:7:observation:42',
    );
    accountA.add(
      titleAr: 'تكرار الحساب الأول',
      bodyAr: 'يجب تجاهله',
      category: 'observation',
      sourceKey: 'station:7:observation:42',
    );
    accountB.add(
      titleAr: 'حدث الحساب الثاني',
      bodyAr: 'المصدر نفسه في حساب آخر',
      category: 'observation',
      sourceKey: 'station:7:observation:42',
    );
    await Future.wait([
      accountA.flushForTesting(),
      accountB.flushForTesting(),
    ]);

    final rows = (jsonDecode(
      backend.values['metra2027.local_notifications.v1']!,
    ) as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    expect(rows, hasLength(2));
    expect(rows.map((row) => row['id']).toSet(), hasLength(2));
    expect(rows.map((row) => row['accountKey']).toSet(),
        containsAll(['account-a', 'account-b']));
  });


  test('padded persisted account scope is rejected without rewriting snapshot',
      () async {
    final backend = _MemorySecureBackend();
    final original = jsonEncode([
      {
        'id': 'n-1',
        'titleAr': 'إشعار',
        'bodyAr': 'نطاق حساب غير صالح',
        'createdAt': DateTime.utc(2026, 12, 6).toIso8601String(),
        'category': 'system',
        'accountKey': ' account-a ',
      }
    ]);
    backend.values['metra2027.local_notifications.v1'] = original;
    final store = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');

    await store.ensureLoaded();
    store.add(
      titleAr: 'إشعار جديد',
      bodyAr: 'يجب عدم الكتابة فوق اللقطة غير الموثوقة',
      category: 'system',
    );
    await store.flushForTesting();

    expect(store.lastPersistError, isNotNull);
    expect(backend.values['metra2027.local_notifications.v1'], original);
  });

  test('padded active account identity is rejected instead of normalized', () async {
    final backend = _MemorySecureBackend();
    final store = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey(' account-a ');
    await store.ensureLoaded();

    expect(store.activeAccountKey, isNull);
    store.add(
      titleAr: 'إشعار غير منسوب',
      bodyAr: 'يجب ألا ينسب إلى حساب آخر',
      category: 'system',
    );
    await store.flushForTesting();

    final rows = jsonDecode(
      backend.values['metra2027.local_notifications.v1']!,
    ) as List;
    expect((rows.single as Map).containsKey('accountKey'), isFalse);
  });

  test('account switching never exposes another account notification feed',
      () async {
    final backend = _MemorySecureBackend();
    final store = LocalNotificationStore.forTesting(
      secureStore: MetraLocalSecureStore.forTesting(backend: backend),
    )..setActiveAccountKey('account-a');
    await store.ensureLoaded();

    store.add(
      titleAr: 'خاص بالحساب الأول',
      bodyAr: 'لا يظهر للحساب الثاني',
      category: 'system',
    );
    expect(store.items.map((item) => item.titleAr), ['خاص بالحساب الأول']);
    expect(store.unreadCount, 1);

    store.setActiveAccountKey('account-b');
    expect(store.items, isEmpty);
    expect(store.unreadCount, 0);

    store.add(
      titleAr: 'خاص بالحساب الثاني',
      bodyAr: 'لا يظهر للحساب الأول',
      category: 'system',
    );
    expect(store.items.map((item) => item.titleAr), ['خاص بالحساب الثاني']);

    store.setActiveAccountKey('account-a');
    expect(store.items.map((item) => item.titleAr), ['خاص بالحساب الأول']);
    expect(store.unreadCount, 1);
  });

}
