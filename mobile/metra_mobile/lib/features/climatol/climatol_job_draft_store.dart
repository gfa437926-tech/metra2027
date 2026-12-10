import 'dart:convert';

import '../../core/security/metra_local_secure_store.dart';
import 'climatol_job_draft.dart';

/// Account- and station-scoped encrypted-at-rest storage for CLIMATOL setup
/// drafts. This stores configuration only; it never represents an executed job.
class ClimatolJobDraftStore {
  ClimatolJobDraftStore({MetraLocalSecureStore? secureStore})
      : _secureStore = secureStore ?? MetraLocalSecureStore.instance;

  final MetraLocalSecureStore _secureStore;

  String _key(String accountKey, String stationId) {
    if (accountKey.isEmpty ||
        accountKey != accountKey.trim() ||
        stationId.isEmpty ||
        stationId != stationId.trim()) {
      throw ArgumentError('A valid account and station scope are required.');
    }
    final scope = base64Url.encode(utf8.encode('$accountKey\u0000$stationId'));
    return 'metra2027.climatol.draft.v1.$scope';
  }

  Future<ClimatolJobDraft?> load({
    required String accountKey,
    required String stationId,
  }) async {
    final raw = await _secureStore.read(key: _key(accountKey, stationId));
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map ||
        decoded['schemaVersion'] != 1 ||
        decoded['kind'] != 'metra.climatol.secure-draft' ||
        decoded['accountKey'] != accountKey ||
        decoded['stationId'] != stationId ||
        decoded['draft'] is! Map) {
      throw const FormatException('Invalid or mismatched CLIMATOL draft scope.');
    }
    final draft = ClimatolJobDraft.tryParse(decoded['draft']);
    if (draft == null || draft.stationId != stationId) {
      throw const FormatException('Invalid CLIMATOL draft payload.');
    }
    return draft;
  }

  Future<void> save({
    required String accountKey,
    required String stationId,
    required ClimatolJobDraft draft,
  }) async {
    if (draft.stationId != stationId) {
      throw ArgumentError('Draft station does not match the storage scope.');
    }
    final key = _key(accountKey, stationId);
    final payload = jsonEncode({
      'schemaVersion': 1,
      'kind': 'metra.climatol.secure-draft',
      'accountKey': accountKey,
      'stationId': stationId,
      'draft': draft.toJson(),
    });
    await _secureStore.write(key: key, value: payload);
    final verified = await _secureStore.read(key: key);
    if (verified != payload) {
      throw StateError('CLIMATOL secure draft read-back verification failed.');
    }
  }

  Future<void> clear({
    required String accountKey,
    required String stationId,
  }) async {
    await _secureStore.delete(_key(accountKey, stationId));
  }
}
