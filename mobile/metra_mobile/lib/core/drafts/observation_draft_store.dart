import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../security/metra_local_secure_store.dart';

/// Local observation drafts (session + on-device persistence).
///
/// Rules:
/// - Never stores passwords, tokens, or session secrets.
/// - Never claims server persistence.
/// - Keyed by stationId + formType (+ active account) so drafts do not leak.
class ObservationDraftStore extends ChangeNotifier {
  ObservationDraftStore._()
      : _secureStore = MetraLocalSecureStore.instance;

  @visibleForTesting
  ObservationDraftStore.forTesting({MetraLocalSecureStore? secureStore})
      : _secureStore = secureStore ?? MetraLocalSecureStore.forTesting();

  final MetraLocalSecureStore _secureStore;

  static ObservationDraftStore _instance = ObservationDraftStore._();

  static ObservationDraftStore get instance => _instance;

  /// Recreates the singleton with the current test secure-store backend.
  ///
  /// Flutter widget tests use separate fake-async zones. Keeping a pending
  /// persistence tail from a previous test can otherwise block the next test.
  @visibleForTesting
  static void resetForTesting() {
    _instance = ObservationDraftStore._();
  }

  static const _prefsKey = 'metra2027.observation_drafts.v2';
  static const _legacyPrefsKey = 'metra2027.observation_drafts.v1';

  final Map<String, ObservationDraft> _drafts = {};
  final Set<String> _dirtyKeys = <String>{};
  bool _loaded = false;
  Future<void>? _loadFuture;
  static final Map<Object, Future<void>> _persistTails = HashMap<Object, Future<void>>.identity();
  final List<_PendingStationClear> _pendingStationClears = <_PendingStationClear>[];
  int _writeGeneration = 0;
  DateTime? _pendingClearAllBefore;
  bool _pendingClearAllPersist = false;
  bool _diskTrusted = true;
  String? _activeAccountKey;
  String? lastPersistError;

  static String keyFor(String stationId, String formType, {String? accountKey}) {
    final station = stationId.trim();
    final type = formType.trim().toLowerCase();
    final account = accountKey?.trim() ?? '';
    if (account.isEmpty) return '$station::$type';
    return '$account::$station::$type';
  }

  bool get isLoaded => _loaded;
  String? get activeAccountKey => _activeAccountKey;

  /// True only when the protected local snapshot is trusted and the last
  /// persistence attempt completed without error.
  bool get isPersistenceHealthy =>
      _diskTrusted &&
      lastPersistError == null &&
      _dirtyKeys.isEmpty &&
      _pendingStationClears.isEmpty;

  /// Waits for queued writes, then reads the protected snapshot back and
  /// verifies every in-memory draft before callers report durable completion.
  Future<void> flush() async {
    await _persist();
    if (!_diskTrusted) return;

    // Concurrent form submissions may supersede an earlier queued snapshot.
    // Drain the latest shared-backend transaction and retry any still-dirty
    // keys before reporting persistence as durable. A single _persist() call
    // can legitimately be superseded while another save is entering the queue.
    final coordinationKey = _secureStore.coordinationKey;
    var drainAttempts = 0;
    while ((_dirtyKeys.isNotEmpty || _pendingStationClears.isNotEmpty) &&
        drainAttempts < 8) {
      final tail = _persistTails[coordinationKey];
      if (tail != null) await tail;
      if (!_diskTrusted) return;
      if (_dirtyKeys.isNotEmpty || _pendingStationClears.isNotEmpty) {
        await _persist();
      }
      if (!_diskTrusted) return;
      drainAttempts++;
    }
    if (_dirtyKeys.isNotEmpty || _pendingStationClears.isNotEmpty) {
      _diskTrusted = false;
      lastPersistError =
          'تعذر تأكيد حفظ المسودات بعد عمليات متزامنة؛ لم يتم إرسال الرصد.';
      notifyListeners();
      return;
    }
    try {
      if (_dirtyKeys.isNotEmpty || _pendingStationClears.isNotEmpty) {
        throw const FormatException('Draft writes remain pending');
      }
      final raw = await _secureStore.read(key: _prefsKey);
      final persisted = <String, ObservationDraft>{};
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) {
          throw const FormatException('Invalid persisted draft snapshot');
        }
        for (final entry in decoded.entries) {
          if (entry.key is! String) {
            throw const FormatException('Invalid persisted draft key');
          }
          final draft = ObservationDraft.tryParse(entry.value);
          if (draft == null ||
              draft.isEmpty ||
              entry.key != keyFor(
                draft.stationId,
                draft.formType,
                accountKey: draft.accountKey,
              ) ||
              persisted.containsKey(entry.key as String)) {
            throw const FormatException('Invalid persisted draft record');
          }
          persisted[entry.key as String] = draft;
        }
      }
      for (final entry in _drafts.entries) {
        final durable = persisted[entry.key];
        if (durable == null ||
            jsonEncode(_canonicalDraftValue(durable.toJson())) !=
                jsonEncode(_canonicalDraftValue(entry.value.toJson()))) {
          throw const FormatException('Draft read-back mismatch');
        }
      }
      if (lastPersistError != null) {
        lastPersistError = null;
        notifyListeners();
      }
    } catch (_) {
      _diskTrusted = false;
      lastPersistError =
          'تعذر التحقق من حفظ المسودات في التخزين المحلي الآمن. لم يتم تأكيد الاسترداد.';
      notifyListeners();
    }
  }

  void setActiveAccountKey(String? key) {
    // Account identifiers are ownership boundaries, not display text. Do not
    // trim a malformed identity into a different account's draft namespace.
    // A padded identifier fails closed to the anonymous (non-submittable) scope.
    final normalized = key == null || key.isEmpty
        ? null
        : (key == key.trim() ? key : null);
    if (_activeAccountKey == normalized) return;
    _activeAccountKey = normalized;
    notifyListeners();
  }

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    final inFlight = _loadFuture;
    if (inFlight != null) return inFlight;
    final future = _loadFromDisk();
    _loadFuture = future;
    return future;
  }

  Future<void> _loadFromDisk() async {
    try {
      var raw = await _secureStore.read(
        key: _prefsKey,
        legacyPreferencesKey: _prefsKey,
      );
      final legacyRaw = await _secureStore.read(
        key: '$_prefsKey.legacy.v1',
        legacyPreferencesKey: _legacyPrefsKey,
      );
      raw ??= legacyRaw;
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is! Map) {
            _diskTrusted = false;
          } else {
            decoded.forEach((key, value) {
              final draft = ObservationDraft.tryParse(value);
              if (key is! String ||
                  draft == null ||
                  draft.isEmpty ||
                  key != keyFor(
                    draft.stationId,
                    draft.formType,
                    accountKey: draft.accountKey,
                  )) {
                // The durable map key is part of the account/station scope.
                // Never silently re-key a malformed or mismatched record.
                _diskTrusted = false;
                return;
              }
              final mapKey = key;
              {
                final clearBefore = _pendingClearAllBefore;
                if (clearBefore != null && !draft.savedAt.isAfter(clearBefore)) {
                  _dirtyKeys.add(mapKey);
                } else if (!_dirtyKeys.contains(mapKey)) {
                  _drafts[mapKey] = draft;
                }
              }
            });
          }
        } catch (_) {
          // Preserve malformed storage rather than replacing it with partial data.
          _diskTrusted = false;
          lastPersistError =
              'تعذر قراءة المسودات المحفوظة بأمان. لم يتم استبدال البيانات.';
        }
      }
    } catch (_) {
      _diskTrusted = false;
      lastPersistError =
          'تعذر فتح التخزين المحلي الآمن. لم يتم تحميل المسودات المحفوظة.';
    } finally {
      _loaded = true;
      _loadFuture = null;
      final clearBefore = _pendingClearAllBefore;
      if (clearBefore != null) {
        _drafts.removeWhere((key, draft) {
          final shouldClear = !draft.savedAt.isAfter(clearBefore);
          if (shouldClear) _dirtyKeys.add(key);
          return shouldClear;
        });
        _pendingClearAllBefore = null;
      }
      final persistClear = _pendingClearAllPersist;
      _pendingClearAllPersist = false;
      notifyListeners();
      if (persistClear && _diskTrusted) {
        // ignore: unawaited_futures
        _persist();
      }
    }
  }

  Future<void> _persist({
    Set<String> forceDirtyKeys = const <String>{},
    Map<String, Map<String, Object?>> conditionalDeleteValues =
        const <String, Map<String, Object?>>{},
  }) async {
    // Resolve startup state before taking a transaction snapshot.
    await ensureLoaded();
    // A newer delete transaction must not be lost if an earlier queued save
    // already removed the same key from _dirtyKeys while it was completing.
    _dirtyKeys.addAll(forceDirtyKeys);
    if (!_diskTrusted ||
        (_dirtyKeys.isEmpty && _pendingStationClears.isEmpty)) {
      return;
    }

    final generation = ++_writeGeneration;
    final dirtyKeys = Set<String>.of(_dirtyKeys);
    final pendingStationClears = List<_PendingStationClear>.of(
      _pendingStationClears,
    );
    final dirtyDrafts = <String, ObservationDraft>{
      for (final key in dirtyKeys)
        if (_drafts.containsKey(key)) key: _drafts[key]!,
    };

    // One queue per Dart isolate coordinates every store instance. Inside
    // the queue, refresh the persisted snapshot and merge only keys changed
    // by this transaction; never write a stale whole-store memory snapshot.
    final coordinationKey = _secureStore.coordinationKey;
    final previousWrite = _persistTails[coordinationKey] ?? Future<void>.value();
    final operation = previousWrite.then((_) async {
      if (generation != _writeGeneration) return;
      try {
        final raw = await _secureStore.read(key: _prefsKey);
        final merged = <String, Object?>{};
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is! Map) {
            throw const FormatException('Invalid persisted draft snapshot');
          }
          for (final entry in decoded.entries) {
            if (entry.key is! String) {
              throw const FormatException('Invalid persisted draft key');
            }
            final draft = ObservationDraft.tryParse(entry.value);
            if (draft == null ||
                draft.isEmpty ||
                entry.key != keyFor(
                  draft.stationId,
                  draft.formType,
                  accountKey: draft.accountKey,
                )) {
              throw const FormatException('Invalid persisted draft scope');
            }
            merged[entry.key as String] = draft.toJson();
          }
        }

        for (final clear in pendingStationClears) {
          merged.removeWhere((_, value) {
            final draft = ObservationDraft.tryParse(value);
            return draft != null && clear.matches(draft);
          });
        }

        for (final key in dirtyKeys) {
          final draft = dirtyDrafts[key];
          if (draft == null) {
            final expectedValues = conditionalDeleteValues[key];
            final persistedValue = merged[key];
            if (expectedValues != null && persistedValue != null) {
              final persistedDraft = ObservationDraft.tryParse(persistedValue);
              if (persistedDraft == null ||
                  !_sameDraftValues(persistedDraft.values, expectedValues)) {
                // A different store may have replaced this draft after this
                // instance loaded. Preserve that newer durable snapshot.
                continue;
              }
            }
            merged.remove(key);
          } else if (pendingStationClears.any((clear) => clear.matches(draft))) {
            merged.remove(key);
          } else {
            merged[key] = draft.toJson();
          }
        }
        if (generation != _writeGeneration) return;
        await _secureStore.write(key: _prefsKey, value: jsonEncode(merged));
        if (generation != _writeGeneration) return;
        _dirtyKeys.removeAll(dirtyKeys);
        _pendingStationClears.removeWhere(pendingStationClears.contains);
        if (lastPersistError != null) {
          lastPersistError = null;
          notifyListeners();
        }
      } catch (_) {
        if (generation != _writeGeneration) return;
        _diskTrusted = false;
        lastPersistError =
            'تعذر حفظ المسودات بأمان. لم يتم استبدال اللقطة المحفوظة.';
        notifyListeners();
      }
    });
    _persistTails[coordinationKey] = operation;
    await operation;
  }

  bool _isVisibleDraft(ObservationDraft draft) {
    final account = _activeAccountKey;
    if (account == null) {
      return draft.accountKey == null || draft.accountKey!.isEmpty;
    }
    return draft.accountKey == account;
  }

  ObservationDraft? get(String stationId, String formType) {
    if (stationId.trim().isEmpty || formType.trim().isEmpty) return null;
    return _drafts[keyFor(
      stationId,
      formType,
      accountKey: _activeAccountKey,
    )];
  }

  /// Reads a draft from the account captured when an asynchronous operation
  /// began, even if the active account has since changed. This is used only
  /// to verify/retain the original operation's durable snapshot; it never
  /// changes the currently visible account scope.
  ObservationDraft? getForAccount(
    String stationId,
    String formType, {
    required String? accountKey,
  }) {
    if (stationId.trim().isEmpty || formType.trim().isEmpty) return null;
    return _drafts[keyFor(
      stationId,
      formType,
      accountKey: accountKey,
    )];
  }

  void save({
    required String stationId,
    required String formType,
    required Map<String, Object?> values,
  }) {
    if (stationId.trim().isEmpty || formType.trim().isEmpty) return;
    final sanitized = <String, Object?>{};
    for (final entry in values.entries) {
      final id = entry.key.trim().toLowerCase();
      if (id.isEmpty) continue;
      if (_looksLikeSecret(id)) continue;
      if (_isEffectivelyEmpty(entry.value)) continue;
      sanitized[entry.key] = entry.value;
    }
    final key = keyFor(stationId, formType, accountKey: _activeAccountKey);
    _dirtyKeys.add(key);
    if (sanitized.isEmpty) {
      final removed = _drafts.remove(key) != null;
      if (removed) notifyListeners();
      if (!_loaded || removed) {
        // Treat an empty save as a clear, including when the old draft has
        // not been loaded into memory yet.
        // ignore: unawaited_futures
        _persist();
      }
      return;
    }
    _drafts[key] = ObservationDraft(
      stationId: stationId.trim(),
      formType: formType.trim().toLowerCase(),
      values: Map.unmodifiable(sanitized),
      savedAt: DateTime.now().toUtc(),
      accountKey: _activeAccountKey,
    );
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
  }

  void clear(String stationId, String formType) {
    clearForAccount(
      stationId,
      formType,
      accountKey: _activeAccountKey,
    );
  }

  /// Clears only the draft owned by the account captured when an operation
  /// began. This prevents a late response from clearing another signed-in
  /// user's draft after an account switch.
  void clearForAccount(
    String stationId,
    String formType, {
    required String? accountKey,
  }) {
    if (stationId.trim().isEmpty || formType.trim().isEmpty) return;
    final key = keyFor(stationId, formType, accountKey: accountKey);
    if (!_loaded) {
      // Remove an in-memory value immediately, and mark the key dirty even
      // when it is not loaded yet so the disk read cannot resurrect it.
      _dirtyKeys.add(key);
      if (_drafts.remove(key) != null) notifyListeners();
      // ignore: unawaited_futures
      _persist();
      return;
    }
    if (_drafts.remove(key) != null) {
      _dirtyKeys.add(key);
      notifyListeners();
      // ignore: unawaited_futures
      _persist();
    }
  }

  /// Removes a draft only when the deletion is durably written to the
  /// protected store. If persistence fails, restore the in-memory draft so
  /// the caller can keep its retry identity paired with the original input.
  static Object? _canonicalDraftValue(Object? value) {
    if (value is Map) {
      if (value.keys.any((key) => key is! String)) {
        throw const FormatException('Draft map keys must be strings');
      }
      final keys = value.keys.cast<String>().toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: _canonicalDraftValue(value[key]),
      };
    }
    if (value is List) {
      return value.map(_canonicalDraftValue).toList(growable: false);
    }
    return value;
  }

  static bool _sameDraftValues(
    Map<String, Object?> current,
    Map<String, Object?> expected,
  ) {
    try {
      return jsonEncode(_canonicalDraftValue(current)) ==
          jsonEncode(_canonicalDraftValue(expected));
    } catch (_) {
      // If values cannot be compared safely, never delete the draft.
      return false;
    }
  }

  Future<bool> clearForAccountAndFlush(
    String stationId,
    String formType, {
    required String? accountKey,
    ObservationDraft? expectedDraft,
    Map<String, Object?>? expectedValues,
  }) async {
    if (stationId.trim().isEmpty || formType.trim().isEmpty) return false;
    await ensureLoaded();
    if (!_diskTrusted) return false;

    final key = keyFor(stationId, formType, accountKey: accountKey);
    final current = _drafts[key];
    // A successful request may finish after the user has edited and saved a
    // newer draft for the same station/form. Only clear the exact payload
    // whose submission was accepted; otherwise preserve the newer input.
    if (expectedDraft != null && !identical(current, expectedDraft)) {
      return false;
    }
    if (expectedValues != null &&
        (current == null ||
            !_sameDraftValues(current.values, expectedValues))) {
      // A stale store cannot prove that the persisted draft still matches
      // the accepted payload. Preserve it rather than reporting a false
      // durable deletion or removing a newer draft written by another store.
      return false;
    }
    final removed = _drafts.remove(key);
    // Mark the key even when this instance has no in-memory copy. Another
    // store instance may have persisted it after this instance was loaded.
    _dirtyKeys.add(key);
    if (removed != null) {
      notifyListeners();
    }

    final expectedForDelete = expectedDraft?.values ?? expectedValues;
    await _persist(
      forceDirtyKeys: {key},
      conditionalDeleteValues: expectedForDelete == null
          ? const <String, Map<String, Object?>>{}
          : {key: expectedForDelete},
    );
    var clearedDurably =
        isPersistenceHealthy && !_drafts.containsKey(key);

    // A successful write call is not sufficient proof of deletion. Read the
    // protected snapshot back and confirm the exact account/station/form key
    // is absent before retiring its idempotency identity.
    if (clearedDurably) {
      try {
        final persisted = await _secureStore.read(key: _prefsKey);
        if (persisted != null && persisted.isNotEmpty) {
          final decoded = jsonDecode(persisted);
          clearedDurably = decoded is Map && !decoded.containsKey(key);
        }
      } catch (_) {
        _diskTrusted = false;
        lastPersistError =
            'تعذر التحقق من حذف المسودة من التخزين المحلي الآمن.';
        clearedDurably = false;
      }
    }

    if (!clearedDurably && removed != null && !_drafts.containsKey(key)) {
      _drafts[key] = removed;
      _dirtyKeys.add(key);
      notifyListeners();
    }
    return clearedDurably;
  }

  void clearStation(String stationId) {
    final id = stationId.trim();
    if (id.isEmpty) return;

    // Record the clear against the account and time at which it was
    // requested. Persistence re-reads the latest protected snapshot and
    // removes matching rows there too, including rows written by another
    // store instance after this instance loaded.
    final clear = _PendingStationClear(
      stationId: id,
      accountKey: _activeAccountKey,
      requestedAt: DateTime.now().toUtc(),
    );
    _pendingStationClears.add(clear);

    void removeMatchingMemoryDrafts() {
      final before = _drafts.length;
      _drafts.removeWhere((key, draft) {
        final shouldClear = clear.matches(draft);
        if (shouldClear) _dirtyKeys.add(key);
        return shouldClear;
      });
      if (_drafts.length != before) notifyListeners();
      // Persist even when the matching rows existed only in the latest
      // protected snapshot and were not present in this instance's memory.
      // ignore: unawaited_futures
      _persist();
    }

    if (!_loaded) {
      // Wait for the initial snapshot before applying the in-memory portion.
      // The pending clear is already registered, so disk-only rows are also
      // filtered by the subsequent transactional persistence.
      // ignore: unawaited_futures
      ensureLoaded().then((_) => removeMatchingMemoryDrafts());
      return;
    }
    removeMatchingMemoryDrafts();
  }

  /// Drops in-memory drafts for the active account only (keeps other accounts).
  void clearActiveAccountMemory() {
    if (_activeAccountKey == null) return;
    final before = _drafts.length;
    _drafts.removeWhere((_, d) => d.accountKey == _activeAccountKey);
    if (_drafts.length != before) notifyListeners();
  }

  void clearAll({bool persist = false}) {
    if (!_loaded) {
      final requestedAt = DateTime.now().toUtc();
      _pendingClearAllBefore = requestedAt;
      _pendingClearAllPersist = _pendingClearAllPersist || persist;
      final before = _drafts.length;
      _drafts.removeWhere((key, draft) {
        final shouldClear = !draft.savedAt.isAfter(requestedAt);
        if (shouldClear) _dirtyKeys.add(key);
        return shouldClear;
      });
      if (_drafts.length != before) notifyListeners();
      // The initial load applies the pending clear before any queued write.
      // ignore: unawaited_futures
      ensureLoaded();
      return;
    }
    if (_drafts.isEmpty) return;
    _dirtyKeys.addAll(_drafts.keys);
    _drafts.clear();
    notifyListeners();
    if (persist) {
      // ignore: unawaited_futures
      _persist();
    }
  }

  int get draftCount => _drafts.values.where(_isVisibleDraft).length;

  bool hasDraft(String stationId, String formType) {
    final draft = get(stationId, formType);
    return draft != null && !draft.isEmpty;
  }

  Set<String> stationsWithDrafts() {
    final stations = <String>{};
    for (final draft in _drafts.values) {
      if (draft.isEmpty) continue;
      if (!_isVisibleDraft(draft)) continue;
      stations.add(draft.stationId);
    }
    return Set.unmodifiable(stations);
  }

  Set<String> formTypesWithDrafts(String stationId) {
    final id = stationId.trim();
    if (id.isEmpty) return const <String>{};
    final types = <String>{};
    for (final draft in _drafts.values) {
      if (draft.stationId != id || draft.isEmpty) continue;
      if (!_isVisibleDraft(draft)) continue;
      types.add(draft.formType);
    }
    return Set.unmodifiable(types);
  }

  List<ObservationDraft> draftsForStation(String stationId) {
    final id = stationId.trim();
    if (id.isEmpty) return const [];
    final list = _drafts.values.where((d) {
      if (d.stationId != id || d.isEmpty) return false;
      return _isVisibleDraft(d);
    }).toList(growable: false);
    final sorted = List<ObservationDraft>.of(list)
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return List.unmodifiable(sorted);
  }

  /// Explicit claim of a legacy (null-account) draft into the active account.
  bool claimUnassignedDraft(String stationId, String formType) {
    final account = _activeAccountKey;
    if (account == null || account.isEmpty) return false;
    final legacyKey = keyFor(stationId, formType, accountKey: null);
    final draft = _drafts[legacyKey];
    if (draft == null || draft.isEmpty) return false;
    final claimedKey = keyFor(stationId, formType, accountKey: account);
    if (_drafts.containsKey(claimedKey)) return false; // no overwrite
    _drafts.remove(legacyKey);
    _dirtyKeys.addAll([legacyKey, claimedKey]);
    _drafts[claimedKey] = ObservationDraft(
      stationId: draft.stationId,
      formType: draft.formType,
      values: draft.values,
      savedAt: DateTime.now().toUtc(),
      accountKey: account,
    );
    notifyListeners();
    // ignore: unawaited_futures
    _persist();
    return true;
  }

  List<ObservationDraft> listUnassignedDrafts() {
    final list = _drafts.values
        .where((d) => !d.isEmpty && (d.accountKey == null || d.accountKey!.isEmpty))
        .toList(growable: false);
    list.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return List.unmodifiable(list);
  }

  static bool _looksLikeSecret(String id) {
    // Normalize separators so snake_case, kebab-case and camelCase
    // credential names receive the same protection. Do not match the bare
    // word "refresh": it can occur in legitimate meteorological fields such
    // as refreshRate and must not cause scientific observations to disappear.
    final normalized = id.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9]'),
      '',
    );
    if (normalized.isEmpty) return false;
    const markers = <String>[
      'password',
      'token',
      'secret',
      'apikey',
      'accesstoken',
      'refreshtoken',
      'sessiontoken',
      'sessionid',
      'sessionkey',
      'jwt',
      'bearer',
      'privatekey',
      'credential',
      'authorization',
    ];
    if (normalized == 'session' || normalized == 'refresh') return true;
    return markers.any(normalized.contains);
  }

  static bool _isEffectivelyEmpty(Object? value) {
    if (value == null) return true;
    if (value is String) return value.trim().isEmpty;
    return false;
  }
}

class _PendingStationClear {
  const _PendingStationClear({
    required this.stationId,
    required this.accountKey,
    required this.requestedAt,
  });

  final String stationId;
  final String? accountKey;
  final DateTime requestedAt;

  bool matches(ObservationDraft draft) {
    final sameAccount = accountKey == null || accountKey!.isEmpty
        ? draft.accountKey == null || draft.accountKey!.isEmpty
        : draft.accountKey == accountKey;
    return draft.stationId == stationId &&
        sameAccount &&
        !draft.savedAt.isAfter(requestedAt);
  }
}

class ObservationDraft {
  const ObservationDraft({
    required this.stationId,
    required this.formType,
    required this.values,
    required this.savedAt,
    this.accountKey,
  });

  final String stationId;
  final String formType;
  final Map<String, Object?> values;
  final DateTime savedAt;
  final String? accountKey;

  bool get isEmpty => values.isEmpty;

  Map<String, Object?> toJson() => {
        'stationId': stationId,
        'formType': formType,
        'values': values,
        'savedAt': savedAt.toUtc().toIso8601String(),
        if (accountKey != null && accountKey!.isNotEmpty) 'accountKey': accountKey,
      };

  static ObservationDraft? tryParse(Object? raw) {
    if (raw is! Map) return null;
    late final Map<String, dynamic> map;
    try {
      map = Map<String, dynamic>.from(raw);
    } on TypeError {
      return null;
    }
    final stationRaw = map['stationId'];
    final formRaw = map['formType'];
    final savedAtRaw = map['savedAt'];
    if (stationRaw is! String ||
        formRaw is! String ||
        savedAtRaw is! String) {
      return null;
    }
    final stationId = stationRaw.trim();
    final formType = formRaw.trim().toLowerCase();
    final savedAt = DateTime.tryParse(savedAtRaw);
    if (stationId.isEmpty || formType.isEmpty || savedAt == null) return null;

    final valuesRaw = map['values'];
    if (valuesRaw is! Map) return null;
    final values = <String, Object?>{};
    for (final entry in valuesRaw.entries) {
      if (entry.key is! String) return null;
      final key = (entry.key as String).trim();
      if (key.isEmpty || values.containsKey(key)) return null;
      values[key] = entry.value;
    }

    final accountRaw = map['accountKey'];
    if (accountRaw != null && accountRaw is! String) return null;
    final accountText = accountRaw as String?;
    // Account identifiers define an ownership boundary. Unlike display
    // fields, never normalize padded persisted identifiers into another
    // account's namespace.
    if (accountText != null && accountText != accountText.trim()) return null;
    final accountKey = accountText?.trim();
    return ObservationDraft(
      stationId: stationId,
      formType: formType,
      values: Map.unmodifiable(values),
      savedAt: savedAt.toUtc(),
      accountKey: (accountKey == null || accountKey.isEmpty) ? null : accountKey,
    );
  }
}
