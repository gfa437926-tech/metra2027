
import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../security/metra_local_secure_store.dart';

import 'local_notification_item.dart';

/// Local notification feed — never invents server push traffic.
class LocalNotificationStore extends ChangeNotifier {
  LocalNotificationStore._()
      : _secureStore = MetraLocalSecureStore.instance;

  @visibleForTesting
  LocalNotificationStore.forTesting({MetraLocalSecureStore? secureStore})
      : _secureStore = secureStore ?? MetraLocalSecureStore.forTesting();

  final MetraLocalSecureStore _secureStore;

  static final LocalNotificationStore instance = LocalNotificationStore._();

  static const _prefsKey = 'metra2027.local_notifications.v1';
  static const _maxItems = 100;
  static int _lastGeneratedIdMicros = 0;

  final List<LocalNotificationItem> _items = [];
  bool _loaded = false;
  bool _loading = false;
  Future<void>? _loadFuture;
  static Future<void> _globalPersistTail = Future<void>.value();
  final Set<String> _dirtyIds = <String>{};
  final List<({String? accountKey, DateTime requestedAt})> _pendingClearRequests = [];
  final List<({String? accountKey, DateTime requestedAt})>
  _pendingMarkAllReadRequests = [];
  int _writeGeneration = 0;
  bool _diskTrusted = true;
  String? _activeAccountKey;
  String? lastPersistError;

  bool get isLoaded => _loaded;
  bool get isLoading => _loading;
  String? get activeAccountKey => _activeAccountKey;

  void setActiveAccountKey(String? key) {
    // Account identifiers are ownership boundaries. Reject padded identities
    // rather than trimming them into a different account's storage namespace.
    final normalized = key == null || key.isEmpty || key != key.trim()
        ? null
        : key;
    if (_activeAccountKey == normalized) return;
    _activeAccountKey = normalized;
    notifyListeners();
  }
  int get unreadCount => _visible.where((i) => !i.read).length;
  List<LocalNotificationItem> get items =>
      List.unmodifiable(_visible.toList(growable: false));

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadFuture ??= _loadFromDisk();
  }

  Future<void> _loadFromDisk() async {
    _loading = true;
    try {
      final raw = await _secureStore.read(
        key: _prefsKey,
        legacyPreferencesKey: _prefsKey,
      );
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          var payloadTrusted = true;
          if (decoded is List) {
            final conflictedIds = <String>{};
            for (final item in decoded) {
              final parsed = LocalNotificationItem.tryParse(item);
              if (parsed == null) {
                payloadTrusted = false;
                continue;
              }
              if (_dirtyIds.contains(parsed.id) ||
                  conflictedIds.contains(parsed.id)) {
                continue;
              }
              final existingIndex = _items.indexWhere((e) => e.id == parsed.id);
              if (existingIndex >= 0) {
                final existing = _items[existingIndex];
                final sameOwner = existing.accountKey == parsed.accountKey;
                if (!sameOwner) {
                  // A stable notification id cannot belong to two accounts.
                  // Quarantine the collision instead of letting file order or
                  // timestamps transfer one account's notification.
                  _items.removeAt(existingIndex);
                  conflictedIds.add(parsed.id);
                  payloadTrusted = false;
                  lastPersistError =
                      'تم عزل إشعارات متعارضة في التخزين المحلي؛ لم تُستبدل البيانات.';
                } else if (parsed.createdAt.isAfter(existing.createdAt)) {
                  _items[existingIndex] = parsed;
                }
                continue;
              }
              final duplicateSourceIndex = parsed.sourceKey == null ||
                      parsed.sourceKey!.isEmpty
                  ? -1
                  : _items.indexWhere((existing) =>
                      existing.accountKey == parsed.accountKey &&
                      existing.sourceKey == parsed.sourceKey &&
                      parsed.createdAt
                              .difference(existing.createdAt)
                              .inSeconds
                              .abs() <
                          60);
              if (duplicateSourceIndex >= 0) {
                final existing = _items[duplicateSourceIndex];
                // Keep a newer in-memory event (usually added during load),
                // otherwise retain the newest persisted event.
                if (!_dirtyIds.contains(existing.id) &&
                    parsed.createdAt.isAfter(existing.createdAt)) {
                  _items[duplicateSourceIndex] = parsed;
                }
                continue;
              }
              _items.add(parsed);
            }
          } else {
            payloadTrusted = false;
          }
          _diskTrusted = payloadTrusted;
          if (!payloadTrusted) {
            lastPersistError =
                'تحتوي لقطة الإشعارات على سجلات غير صالحة؛ تم عزلها ولم تُستبدل.';
          }
          _items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        } catch (_) {
          _diskTrusted = false;
          lastPersistError =
              'تعذر قراءة الإشعارات المحفوظة بأمان. لم يتم استبدال البيانات.';
        }
      }
    } catch (_) {
      _diskTrusted = false;
      lastPersistError =
          'تعذر فتح التخزين المحلي الآمن. لم يتم تحميل الإشعارات المحفوظة.';
    } finally {
      _loaded = true;
      _loading = false;
      var clearedAny = false;
      for (final request in _pendingClearRequests) {
        final removed = _items
            .where((item) =>
                _isVisibleForAccount(item, request.accountKey) &&
                !item.createdAt.isAfter(request.requestedAt))
            .toList(growable: false);
        if (removed.isEmpty) continue;
        _dirtyIds.addAll(removed.map((item) => item.id));
        final removedIds = removed.map((item) => item.id).toSet();
        _items.removeWhere((item) => removedIds.contains(item.id));
        clearedAny = true;
      }
      _pendingClearRequests.clear();
      var markedAnyRead = false;
      for (final request in _pendingMarkAllReadRequests) {
        for (var i = 0; i < _items.length; i++) {
          final item = _items[i];
          final belongsToAccount =
              _isVisibleForAccount(item, request.accountKey);
          if (belongsToAccount &&
              !item.read &&
              !item.createdAt.isAfter(request.requestedAt)) {
            _items[i] = item.copyWith(read: true);
            _dirtyIds.add(item.id);
            markedAnyRead = true;
          }
        }
      }
      _pendingMarkAllReadRequests.clear();
      notifyListeners();
      if ((clearedAny || markedAnyRead) && _diskTrusted) {
        // ignore: unawaited_futures
        _persist();
      }
    }
  }

  Future<void> _persist() async {
    await ensureLoaded();
    if (!_diskTrusted || _dirtyIds.isEmpty) return;

    final generation = ++_writeGeneration;
    final dirtyIds = Set<String>.of(_dirtyIds);
    final dirtyItems = <String, LocalNotificationItem>{
      for (final item in _items)
        if (dirtyIds.contains(item.id)) item.id: item,
    };

    // Coordinate store instances in this isolate and merge only this
    // transaction's changed IDs into the latest durable snapshot.
    final operation = _globalPersistTail.then((_) async {
      if (!_diskTrusted || generation != _writeGeneration) return;
      try {
        final raw = await _secureStore.read(key: _prefsKey);
        final merged = <String, LocalNotificationItem>{};
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is! List) {
            throw const FormatException('Invalid notification snapshot');
          }
          for (final row in decoded) {
            final item = LocalNotificationItem.tryParse(row);
            if (item == null) {
              throw const FormatException('Invalid notification record');
            }
            final previous = merged[item.id];
            if (previous != null && previous.accountKey != item.accountKey) {
              throw const FormatException('Conflicting notification ownership');
            }
            merged[item.id] = item;
          }
        }

        for (final id in dirtyIds) {
          final replacement = dirtyItems[id];
          if (replacement == null) {
            merged.remove(id);
          } else {
            final persisted = merged[id];
            if (persisted != null &&
                persisted.accountKey != replacement.accountKey) {
              throw const FormatException('Notification ownership changed');
            }
            merged[id] = replacement;
          }
        }

        final ordered = merged.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final payload = ordered.take(_maxItems)
            .map((item) => item.toJson()).toList(growable: false);
        if (generation != _writeGeneration) return;
        await _secureStore.write(key: _prefsKey, value: jsonEncode(payload));
        if (generation != _writeGeneration) return;
        _dirtyIds.removeAll(dirtyIds);
        _diskTrusted = true;
        if (lastPersistError != null) {
          lastPersistError = null;
          notifyListeners();
        }
      } catch (_) {
        if (generation != _writeGeneration) return;
        _diskTrusted = false;
        lastPersistError =
            'تعذر حفظ الإشعارات بأمان. لم يتم استبدال اللقطة المحفوظة.';
        notifyListeners();
      }
    });
    _globalPersistTail = operation.catchError((_) {});
    await operation;
  }

  @visibleForTesting
  Future<void> flushForTesting() => _persist();

  bool _isVisibleForAccount(LocalNotificationItem item, String? accountKey) {
    if (accountKey != null) return item.accountKey == accountKey;
    return item.accountKey == null || item.accountKey!.isEmpty;
  }

  bool _isVisible(LocalNotificationItem item) =>
      _isVisibleForAccount(item, _activeAccountKey);

  static String _nextNotificationId() {
    final current = DateTime.now().toUtc().microsecondsSinceEpoch;
    final next = current > _lastGeneratedIdMicros
        ? current
        : _lastGeneratedIdMicros + 1;
    _lastGeneratedIdMicros = next;
    return 'n-$next';
  }

  void add({
    required String titleAr,
    required String bodyAr,
    required String category,
    String? sourceKey,
  }) {
    // Avoid flooding identical events for the same local source in one minute.
    if (sourceKey != null && sourceKey.isNotEmpty) {
      final now = DateTime.now().toUtc();
      final dup = _items.any(
        (e) =>
            e.accountKey == _activeAccountKey &&
            e.sourceKey == sourceKey &&
            now.difference(e.createdAt).inSeconds.abs() < 60,
      );
      if (dup) return;
    }
    final item = LocalNotificationItem(
      id: _nextNotificationId(),
      titleAr: titleAr,
      bodyAr: bodyAr,
      createdAt: DateTime.now().toUtc(),
      category: category,
      sourceKey: sourceKey,
      accountKey: _activeAccountKey,
    );
    _items.insert(0, item);
    _dirtyIds.add(item.id);
    while (_items.length > _maxItems) {
      final removed = _items.removeLast();
      _dirtyIds.add(removed.id);
    }
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
  }

  void markRead(String id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index < 0 || _items[index].read || !_isVisible(_items[index])) return;
    _items[index] = _items[index].copyWith(read: true);
    _dirtyIds.add(id);
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
  }

  void markAllRead() {
    if (!_loaded) {
      _pendingMarkAllReadRequests.add((
        accountKey: _activeAccountKey,
        requestedAt: DateTime.now().toUtc(),
      ));
      // ignore: unawaited_futures
      ensureLoaded();
      return;
    }
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      if (_isVisible(_items[i]) && !_items[i].read) {
        _items[i] = _items[i].copyWith(read: true);
        _dirtyIds.add(_items[i].id);
        changed = true;
      }
    }
    if (!changed) return;
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
  }

  void clearAll() {
    if (!_loaded) {
      // Preserve the intent across the initial disk read; otherwise old
      // notifications can reappear after an early clear action.
      _pendingClearRequests.add((
        accountKey: _activeAccountKey,
        requestedAt: DateTime.now().toUtc(),
      ));
      // ignore: unawaited_futures
      ensureLoaded();
      return;
    }
    final removed = _items.where(_isVisible).toList(growable: false);
    if (removed.isEmpty) return;
    _dirtyIds.addAll(removed.map((item) => item.id));
    _items.removeWhere(_isVisible);
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
  }

  Iterable<LocalNotificationItem> get _visible sync* {
    for (final item in _items) {
      if (_isVisible(item)) yield item;
    }
  }

  List<LocalNotificationItem> filtered(String filter) {
    final visible = _visible.toList(growable: false);
    switch (filter) {
      case 'unread':
        return visible.where((e) => !e.read).toList(growable: false);
      case 'read':
        return visible.where((e) => e.read).toList(growable: false);
      default:
        return List.unmodifiable(visible);
    }
  }
}
