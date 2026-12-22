import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../api_config.dart';

const metraApiBaseUrl = ApiConfig.baseUrl;

class MetraApiException implements Exception {
  const MetraApiException(this.statusCode, this.code);
  final int statusCode;
  final String code;
  @override
  String toString() => 'MetraApiException($statusCode, $code)';
}

class MetraValidationIssue {
  const MetraValidationIssue({required this.field, required this.message});
  final String field;
  final String message;
}

class MetraObservationValidation {
  const MetraObservationValidation({required this.isValid, required this.issues});
  final bool isValid;
  final List<MetraValidationIssue> issues;
}

/// Immutable projection returned by the existing station audit read endpoint.
class StationAuditEvent {
  const StationAuditEvent({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.occurredAt,
    this.actorId,
    this.reason,
    this.targetUserId,
    this.roleCode,
    this.previousStatus,
    this.resultingStatus,
    this.validFrom,
    this.validTo,
  });

  final int id;
  final String entityType;
  final String entityId;
  final String action;
  final String? actorId;
  final String? reason;
  final DateTime occurredAt;
  final String? targetUserId;
  final String? roleCode;
  final String? previousStatus;
  final String? resultingStatus;
  final String? validFrom;
  final String? validTo;

  factory StationAuditEvent.fromJson(Map<String, dynamic> json) {
    String requiredText(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException('invalid_station_audit_event');
      }
      return value;
    }

    String? optionalText(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! String) {
        throw const FormatException('invalid_station_audit_event');
      }
      final normalized = value.trim();
      return normalized.isEmpty ? null : normalized;
    }

    final rawId = json['id'];
    final id = rawId is int ? rawId : rawId is num ? rawId.toInt() : null;
    final occurredAt = DateTime.tryParse('${json['occurred_at'] ?? ''}');
    if (id == null || id < 1 || occurredAt == null) {
      throw const FormatException('invalid_station_audit_event');
    }

    return StationAuditEvent(
      id: id,
      entityType: requiredText('entity_type'),
      entityId: requiredText('entity_id'),
      action: requiredText('action'),
      actorId: optionalText('actor_id'),
      reason: optionalText('reason'),
      occurredAt: occurredAt.toUtc(),
      targetUserId: optionalText('target_user_id'),
      roleCode: optionalText('role_code'),
      previousStatus: optionalText('previous_status'),
      resultingStatus: optionalText('resulting_status'),
      validFrom: optionalText('valid_from'),
      validTo: optionalText('valid_to'),
    );
  }
}

class ObservationQueueItem {
  const ObservationQueueItem({required this.id, required this.stationId,
    required this.observationType, required this.observedAt,
    required this.status, this.payload = const {}});
  final String id;
  final String stationId;
  final String observationType;
  final DateTime observedAt;
  final String status;
  final Map<String, dynamic> payload;

  factory ObservationQueueItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final stationId = json['station_id'];
    final type = json['observation_type'];
    final observedAt = DateTime.tryParse('${json['observed_at'] ?? ''}');
    if (id is! String || stationId is! String || type is! String || observedAt == null) {
      throw const FormatException('invalid_observation_queue_item');
    }
    final rawPayload = json['payload'];
    return ObservationQueueItem(id: id, stationId: stationId,
      observationType: type, observedAt: observedAt,
      status: json['status'] is String ? json['status'] as String : 'submitted',
      payload: rawPayload is Map<String, dynamic> ? rawPayload : const {});
  }
}



class ReturnedObservationItem {
  const ReturnedObservationItem({
    required this.id,
    required this.stationId,
    required this.observationType,
    required this.observedAt,
    required this.updatedAt,
    required this.status,
    required this.reviewNote,
    required this.payload,
  });

  final String id;
  final String stationId;
  final String observationType;
  final DateTime observedAt;
  final DateTime updatedAt;
  final String status;
  final String? reviewNote;
  final Map<String, dynamic> payload;

  factory ReturnedObservationItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final stationId = json['station_id'];
    final type = json['observation_type'];
    final observedAt = DateTime.tryParse('${json['observed_at'] ?? ''}');
    final updatedAt = DateTime.tryParse('${json['updated_at'] ?? ''}');
    final status = json['status'];
    final rawPayload = json['payload'];
    final reviewNote = json['review_note'];
    if (id is! String ||
        stationId is! String ||
        type is! String ||
        observedAt == null ||
        updatedAt == null ||
        status != 'returned' ||
        rawPayload is! Map ||
        rawPayload.keys.any((key) => key is! String) ||
        (reviewNote != null && reviewNote is! String)) {
      throw const FormatException('invalid_returned_observation');
    }

    return ReturnedObservationItem(
      id: id,
      stationId: stationId,
      observationType: type,
      observedAt: observedAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      status: status as String,
      reviewNote: reviewNote as String?,
      payload: Map<String, dynamic>.from(rawPayload),
    );
  }
}


class ObservationArchiveItem {
  const ObservationArchiveItem({
    required this.id,
    required this.stationId,
    required this.observationType,
    required this.observedAtUtc,
    required this.createdAtUtc,
    required this.sourceSystem,
    required this.sourceTable,
    required this.sourceRecordId,
    required this.payload,
  });

  final String id;
  final String stationId;
  final String observationType;
  final DateTime observedAtUtc;
  final DateTime createdAtUtc;
  final String sourceSystem;
  final String sourceTable;
  final String sourceRecordId;
  final Map<String, dynamic> payload;

  factory ObservationArchiveItem.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException('invalid_observation_archive_item');
      }
      return value;
    }

    final observedAt = DateTime.tryParse('${json['observedAtUtc'] ?? ''}');
    final createdAt = DateTime.tryParse('${json['createdAtUtc'] ?? ''}');
    final rawPayload = json['payload'];
    if (observedAt == null || createdAt == null ||
        rawPayload is! Map || rawPayload.keys.any((key) => key is! String)) {
      throw const FormatException('invalid_observation_archive_item');
    }

    return ObservationArchiveItem(
      id: requiredString('id'),
      stationId: requiredString('stationId'),
      observationType: requiredString('observationType'),
      observedAtUtc: observedAt.toUtc(),
      createdAtUtc: createdAt.toUtc(),
      sourceSystem: requiredString('sourceSystem'),
      sourceTable: requiredString('sourceTable'),
      sourceRecordId: requiredString('sourceRecordId'),
      payload: Map<String, dynamic>.from(rawPayload),
    );
  }
}

class ObservationArchivePage {
  const ObservationArchivePage({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<ObservationArchiveItem> items;
  final bool hasMore;
  final String? nextCursor;

  factory ObservationArchivePage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final hasMore = json['hasMore'];
    final nextCursor = json['nextCursor'];
    if (rawItems is! List || hasMore is! bool ||
        (nextCursor != null && nextCursor is! String)) {
      throw const FormatException('invalid_observation_archive_page');
    }
    return ObservationArchivePage(
      items: rawItems.map((item) {
        if (item is! Map || item.keys.any((key) => key is! String)) {
          throw const FormatException('invalid_observation_archive_item');
        }
        return ObservationArchiveItem.fromJson(
          Map<String, dynamic>.from(item),
        );
      }).toList(growable: false),
      hasMore: hasMore,
      nextCursor: nextCursor as String?,
    );
  }
}

class StationDirectoryItem {
  const StationDirectoryItem({required this.id, required this.localCode,
    required this.nameArabic, required this.nameEnglish, required this.stationType,
    required this.operationalStatus, required this.approvalStatus, required this.isDemo,
    this.latitude, this.longitude, this.wmoStationId, this.elevationM,
    this.coordinateSource, this.coordinateAccuracyM});
  final String id, localCode, nameArabic, nameEnglish, stationType;
  final String operationalStatus, approvalStatus;
  final bool isDemo;
  final double? latitude, longitude;
  final String? wmoStationId;
  final double? elevationM;
  final String? coordinateSource;
  final double? coordinateAccuracyM;
  bool get hasCoordinates => latitude != null && longitude != null;
  bool get hasValidCoordinates => hasCoordinates &&
      latitude! >= -90 && latitude! <= 90 &&
      longitude! >= -180 && longitude! <= 180;
  factory StationDirectoryItem.fromJson(Map<String, dynamic> json) {
    for (final key in ['id','name_ar','station_type','operational_status','approval_status']) {
      if (json[key] is! String) throw const FormatException('invalid_station_directory_item');
    }
    String optionalText(String key) {
      final value = json[key];
      if (value == null) return '';
      if (value is String) return value;
      throw const FormatException('invalid_station_directory_item');
    }
    final nameArabic = json['name_ar'] as String;
    final englishName = optionalText('name_en');
    if (!MetraApiClient._uuidPattern.hasMatch(json['id'] as String)) {
      throw const FormatException('invalid_station_directory_item');
    }
    if (json['is_demo'] is! bool) {
      // A missing or malformed demo flag must never be interpreted as a
      // production station and admitted into the selectable directory.
      throw const FormatException('invalid_station_directory_item');
    }
    double? number(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value');
    double? lat, lon;
    Map<String, dynamic>? point;
    final coords = json['station_coordinates'];
    if (coords is List && coords.isNotEmpty && coords.first is Map) {
      point = Map<String, dynamic>.from(coords.first as Map);
      lat = number(point['latitude']);
      lon = number(point['longitude']);
    }
    return StationDirectoryItem(id: json['id'] as String,
      localCode: optionalText('local_station_code'),
      nameArabic: nameArabic,
      nameEnglish: englishName.isEmpty ? nameArabic : englishName,
      stationType: json['station_type'] as String,
      operationalStatus: json['operational_status'] as String,
      approvalStatus: json['approval_status'] as String, isDemo: json['is_demo'] as bool,
      latitude: lat, longitude: lon, wmoStationId: json['wmo_station_id'] as String?,
      elevationM: number(json['elevation_m']),
      coordinateSource: point?['coordinate_source'] is String
          ? point!['coordinate_source'] as String : null,
      coordinateAccuracyM: point == null ? null : number(point['accuracy_m']));
  }
}


/// API wrapper. Supply a current Supabase access token from the auth layer.
class MetraApiClient {
  MetraApiClient({required this.accessTokenProvider,
    String baseUrl = metraApiBaseUrl, http.Client? client,
    Duration requestTimeout = const Duration(seconds: 30)})
      : _baseUri = Uri.tryParse(baseUrl.trim()),
        _client = client ?? http.Client(),
        _requestTimeout = requestTimeout;

  final Future<String?> Function() accessTokenProvider;
  final Uri? _baseUri;
  final http.Client _client;
  final Duration _requestTimeout;
  bool get isConfigured => ApiConfig.isValidUrl(
    _baseUri?.toString() ?? '',
    allowLocalHttp: ApiConfig.isLocalMode,
  );

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  void _requireUuid(String value, String code) {
    if (!_uuidPattern.hasMatch(value)) {
      throw MetraApiException(400, code);
    }
  }

  Future<List<StationDirectoryItem>> getStationDirectory({
    int limit = 250, int offset = 0, String? stationType,
  }) async {
    if (limit < 1 || limit > 500 || offset < 0) {
      throw const MetraApiException(400, 'invalid_pagination');
    }
    if (stationType != null && !const {'classic', 'automatic', 'synoptic'}.contains(stationType)) {
      throw const MetraApiException(400, 'invalid_station_type');
    }
    final filter = stationType == null ? '' : '&stationType=$stationType';
    final response = await _send('GET', '/api/v1/stations?limit=$limit&offset=$offset$filter');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) throw const FormatException('invalid_station_directory');
    final rows = decoded.map((item) => StationDirectoryItem.fromJson(
      Map<String, dynamic>.from(item as Map))).toList(growable: false);
    final seenIds = <String>{};
    for (final row in rows) {
      if (!seenIds.add(row.id)) {
        throw const FormatException('duplicate_station_directory_item');
      }
    }
    return rows;
  }

  Future<List<StationDirectoryItem>> getAllStationDirectory({
    String? stationType,
  }) async {
    const pageSize = 500;
    const maximumRows = 10000;
    final stations = <StationDirectoryItem>[];
    final seenStationIds = <String>{};
    for (var offset = 0; offset < maximumRows; offset += pageSize) {
      final page = await getStationDirectory(
        limit: pageSize,
        offset: offset,
        stationType: stationType,
      );
      if (page.length > pageSize) {
        throw const FormatException('station_directory_page_exceeds_limit');
      }
      for (final station in page) {
        if (!seenStationIds.add(station.id)) {
          throw const FormatException('duplicate_station_directory_item');
        }
      }
      stations.addAll(page);
      if (page.length < pageSize) return stations;
    }

    // The cap is inclusive: exactly 10,000 rows is valid. Probe one additional
    // row so the client can distinguish an exact-boundary directory from a
    // truncated directory that contains more records.
    final overflowProbe = await getStationDirectory(
      limit: 1,
      offset: maximumRows,
      stationType: stationType,
    );
    if (overflowProbe.isEmpty) return stations;
    throw const MetraApiException(413, 'station_directory_limit_exceeded');
  }

  /// Reads the authenticated station-scoped user directory.
  Future<List<Map<String, dynamic>>> getStationUsers(
    String stationId, {
    int limit = 250,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 500) throw const MetraApiException(400, 'invalid_limit');
    final response = await _send('GET',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/users?limit=$limit');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) throw const FormatException('invalid_station_user_directory');
    return decoded.map((item) => Map<String, dynamic>.from(item as Map)).toList(growable: false);
  }

  Future<void> decideStationRegistrationRequest({
    required String stationId,
    required String requestId,
    required String decision,
    String? note,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(requestId, 'invalid_registration_request_id');
    if (decision != 'approve' && decision != 'reject') throw const MetraApiException(400, 'invalid_registration_decision');
    if (decision == 'reject' && (note == null || note.trim().isEmpty)) {
      throw const MetraApiException(400, 'registration_rejection_reason_required');
    }
    if (note != null && (note.length > 2000 || note != note.trim() ||
        note.contains(RegExp(r'[\x00-\x1F\x7F]')))) {
      throw const MetraApiException(400, 'invalid_registration_note');
    }
    await _send('POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/registration-requests/${Uri.encodeComponent(requestId)}/decision',
      body: {'decision': decision, 'note': note});
  }

  Future<List<ObservationQueueItem>> getReviewQueue(String stationId, {int limit = 50}) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 100) throw const MetraApiException(400, 'invalid_limit');
    final response = await _send('GET',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/observations?limit=$limit');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) throw const FormatException('invalid_observation_queue');
    return decoded.map((item) => ObservationQueueItem.fromJson(
      Map<String, dynamic>.from(item as Map))).toList(growable: false);
  }

  Future<List<ReturnedObservationItem>> getReturnedObservations(
    String stationId, {int limit = 50}) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 100) {
      throw const MetraApiException(400, 'invalid_limit');
    }
    final response = await _send('GET',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/observations/returned?limit=$limit');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const FormatException('invalid_returned_observations');
    }
    return decoded.map((item) => ReturnedObservationItem.fromJson(
      Map<String, dynamic>.from(item as Map))).toList(growable: false);
  }

  Future<Map<String, dynamic>> resubmitReturnedObservation({
    required String stationId,
    required String observationId,
    required String observationType,
    required DateTime observedAt,
    required Map<String, dynamic> payload,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(observationId, 'invalid_observation_id');
    if (!const {'hourly', 'daily', 'phenomenon'}.contains(observationType)) {
      throw const MetraApiException(400, 'unsupported_observation_type');
    }
    final encodedPayload = jsonEncode(payload);
    if (utf8.encode(encodedPayload).length > 65536) {
      throw const MetraApiException(413, 'observation_payload_too_large');
    }
    final frozenPayload = jsonDecode(encodedPayload) as Map<String, dynamic>;
    final response = await _send(
      'POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/observations/'
          '${Uri.encodeComponent(observationId)}/resubmit',
      body: {
        'observationType': observationType,
        'observedAt': observedAt.toUtc().toIso8601String(),
        'payload': frozenPayload,
      },
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('invalid_observation_resubmission_response');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> decideObservation({
    required String stationId,
    required String observationId,
    required String decision,
    String? note,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(observationId, 'invalid_observation_id');
    if (decision != 'approve' && decision != 'return_for_correction') {
      throw const MetraApiException(400, 'invalid_observation_decision');
    }
    if (decision == 'return_for_correction' && (note == null || note.trim().isEmpty)) {
      throw const MetraApiException(400, 'decision_note_required');
    }
    if (note != null && (note.length > 2000 || note != note.trim() ||
        note.contains(RegExp(r'[\x00-\x1F\x7F]')))) {
      throw const MetraApiException(400, 'invalid_decision_note');
    }
    await _send('POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/observations/${Uri.encodeComponent(observationId)}/decision',
      body: {'decision': decision, 'note': note});
  }

  Future<List<Map<String, dynamic>>> getRegistrationRoles() =>
      _getJsonRecords('/api/v1/registration-roles', 'invalid_registration_roles');

  Future<Map<String, dynamic>> getMyRegistrationStatus() async {
    final response = await _send('GET', '/api/v1/account/registration-status');
    return _decodeJsonObject(response, 'invalid_registration_status');
  }

  Future<Map<String, dynamic>> submitRegistrationRequest({
    required String firstName,
    required String fatherName,
    required String lastName,
    String? phone,
    required String roleCode,
    required String stationId,
    required String idempotencyKey,
  }) async {
    _requireUuid(stationId, 'invalid_registration_station');
    for (final value in [firstName, fatherName, lastName]) {
      final text = value.trim();
      if (text.isEmpty || text.length > 120 ||
          text.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
        throw const MetraApiException(400, 'invalid_registration_name');
      }
    }
    final normalizedPhone = phone?.trim();
    if (normalizedPhone != null &&
        (normalizedPhone.length > 40 ||
            normalizedPhone.contains(RegExp(r'[\x00-\x1F\x7F]')))) {
      throw const MetraApiException(400, 'invalid_registration_phone');
    }
    final role = roleCode.trim();
    if (role.isEmpty || role.length > 128 ||
        role.runes.any((value) => value < 0x20 || value == 0x7f)) {
      throw const MetraApiException(400, 'invalid_registration_role');
    }
    final key = idempotencyKey.trim();
    if (key.isEmpty || key.length > 128 || key != idempotencyKey ||
        key.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      throw const MetraApiException(400, 'invalid_registration_idempotency_key');
    }
    final response = await _send('POST', '/api/v1/registration-requests', body: {
      'firstName': firstName.trim(),
      'fatherName': fatherName.trim(),
      'lastName': lastName.trim(),
      if (normalizedPhone != null && normalizedPhone.isNotEmpty)
        'phone': normalizedPhone,
      'roleCode': role,
      'stationId': stationId,
      'termsVersion': 'metra-terms-2026-11',
      'idempotencyKey': key,
    });
    return _decodeJsonObject(response, 'invalid_registration_submission_response');
  }

  Future<List<Map<String, dynamic>>> getStationRegistrationRequests(
    String stationId, {int limit = 50}
  ) {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 100) throw const MetraApiException(400, 'invalid_limit');
    return _getJsonRecords(
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/registration-requests?limit=$limit',
      'invalid_station_registration_queue',
    );
  }

  Future<List<StationAuditEvent>> getStationAuditLog(
    String stationId, {int limit = 100}
  ) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 250) throw const MetraApiException(400, 'invalid_limit');
    final rows = await _getJsonRecords(
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/audit-log?limit=$limit',
      'invalid_station_audit_log',
    );
    return rows
        .map(StationAuditEvent.fromJson)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getStationAssignableRoles(String stationId) {
    _requireUuid(stationId, 'invalid_station_id');
    return _getJsonRecords(
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/assignable-roles',
      'invalid_assignable_roles',
    );
  }

  Future<void> requestStationAssignment({
    required String stationId,
    required String userId,
    required String roleCode,
    required String reason,
    DateTime? validFrom,
    DateTime? validTo,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(userId, 'invalid_user_id');
    final role = roleCode.trim();
    if (role != 'observer' && role != 'station_auditor') {
      throw const MetraApiException(400, 'station_role_not_assignable');
    }
    final note = reason.trim();
    if (note.length < 5 || note.length > 2000 ||
        note.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      throw const MetraApiException(400, 'invalid_assignment_reason');
    }
    final start = (validFrom ?? DateTime.now()).toUtc();
    if (validTo != null && !validTo.toUtc().isAfter(start)) {
      throw const MetraApiException(400, 'invalid_assignment_validity');
    }
    await _send(
      'POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/assignments',
      body: {
        'userId': userId,
        'roleCode': role,
        'reason': note,
        'validFrom': start.toIso8601String(),
        if (validTo != null) 'validTo': validTo.toUtc().toIso8601String(),
      },
    );
  }

  Future<void> decideStationAssignment({
    required String stationId,
    required String assignmentId,
    required String decision,
    String? note,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(assignmentId, 'invalid_assignment_id');
    if (decision != 'approve' && decision != 'reject') {
      throw const MetraApiException(400, 'invalid_assignment_decision');
    }
    final reason = note?.trim();
    if (decision == 'reject' && (reason == null || reason.isEmpty)) {
      throw const MetraApiException(400, 'assignment_rejection_reason_required');
    }
    if (reason != null && (reason.length > 2000 ||
        reason.contains(RegExp(r'[\x00-\x1F\x7F]')))) {
      throw const MetraApiException(400, 'invalid_assignment_note');
    }
    await _send(
      'POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/assignments/${Uri.encodeComponent(assignmentId)}/decision',
      body: {'decision': decision, if (reason != null) 'note': reason},
    );
  }

  Future<void> revokeStationAssignment({
    required String stationId,
    required String assignmentId,
    required String reason,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(assignmentId, 'invalid_assignment_id');
    final note = reason.trim();
    if (note.length < 5 || note.length > 2000 ||
        note.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      throw const MetraApiException(400, 'invalid_assignment_revocation_reason');
    }
    await _send(
      'POST',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/assignments/${Uri.encodeComponent(assignmentId)}/revoke',
      body: {'reason': note},
    );
  }

  Future<List<Map<String, dynamic>>> getAuthorities() =>
      _getJsonRecords('/api/v1/authorities', 'invalid_authority_catalogue');

  Future<List<Map<String, dynamic>>> getAuthorityMembershipRoles(String authorityId) {
    _requireUuid(authorityId, 'invalid_authority_id');
    return _getJsonRecords(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/membership-roles',
      'invalid_authority_membership_roles',
    );
  }

  Future<List<Map<String, dynamic>>> getAuthorityPermissionOptions(String authorityId) {
    _requireUuid(authorityId, 'invalid_authority_id');
    return _getJsonRecords(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/permission-options',
      'invalid_authority_permission_options',
    );
  }

  static const authorityAccessKinds = {
    'membership', 'permission_grant', 'membership_active', 'permission_grant_active'
  };

  Future<List<Map<String, dynamic>>> getAuthorityAccessQueue(
    String authorityId, {required String kind, int limit = 50}
  ) {
    _requireUuid(authorityId, 'invalid_authority_id');
    if (!authorityAccessKinds.contains(kind) || limit < 1 || limit > 100) {
      throw const MetraApiException(400, 'invalid_authority_access_queue');
    }
    return _getJsonRecords(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/access-queue?kind=${Uri.encodeQueryComponent(kind)}&limit=$limit',
      'invalid_authority_access_queue',
    );
  }

  Future<List<Map<String, dynamic>>> getAuthorityAccessAudit(
    String authorityId, {int limit = 50}
  ) {
    _requireUuid(authorityId, 'invalid_authority_id');
    if (limit < 1 || limit > 100) throw const MetraApiException(400, 'invalid_limit');
    return _getJsonRecords(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/access-audit?limit=$limit',
      'invalid_authority_access_audit',
    );
  }

  Future<void> requestAuthorityMembership({
    required String authorityId,
    required String roleCode,
    required String reason,
    String? userId,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    final role = roleCode.trim();
    if (role.isEmpty || role.length > 128 ||
        role.runes.any((value) => value < 0x20 || value == 0x7f)) {
      throw const MetraApiException(400, 'invalid_authority_role');
    }
    if (userId != null) _requireUuid(userId, 'invalid_user_id');
    final normalizedReason = _normalizeAuthorityReason(reason);
    await _send(
      'POST',
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/memberships',
      body: {
        'userId': userId,
        'roleCode': role,
        'reason': normalizedReason,
      },
    );
  }

  Future<void> requestAuthorityPermissionGrant({
    required String authorityId,
    required String permissionCode,
    required String reason,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    final code = permissionCode.trim();
    if (code.isEmpty || code.length > 128 ||
        code.runes.any((value) => value < 0x20 || value == 0x7f)) {
      throw const MetraApiException(400, 'invalid_authority_permission');
    }
    final normalizedReason = _normalizeAuthorityReason(reason);
    await _send(
      'POST',
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/permission-grants',
      body: {
        'permissionCode': code,
        'reason': normalizedReason,
      },
    );
  }

  Future<void> revokeAuthorityMembership({
    required String authorityId,
    required String membershipId,
    required String reason,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    _requireUuid(membershipId, 'invalid_membership_id');
    final normalizedReason = _normalizeAuthorityReason(reason);
    await _send(
      'POST',
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/memberships/${Uri.encodeComponent(membershipId)}/revocation',
      body: {'reason': normalizedReason},
    );
  }

  Future<void> revokeAuthorityPermissionGrant({
    required String authorityId,
    required String grantId,
    required String reason,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    _requireUuid(grantId, 'invalid_grant_id');
    final normalizedReason = _normalizeAuthorityReason(reason);
    await _send(
      'POST',
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/permission-grants/${Uri.encodeComponent(grantId)}/revocation',
      body: {'reason': normalizedReason},
    );
  }

  String _normalizeAuthorityReason(String reason) {
    final normalized = reason.trim();
    if (normalized.length < 5 || normalized.length > 2000 ||
        normalized.runes.any((value) => value < 0x20 || value == 0x7f)) {
      throw const MetraApiException(400, 'authority_reason_required');
    }
    return normalized;

  }
  Future<void> decideAuthorityMembership({
    required String authorityId,
    required String membershipId,
    required String decision,
    required String reason,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    _requireUuid(membershipId, 'invalid_membership_id');
    await _decideAuthorityAccess(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/memberships/${Uri.encodeComponent(membershipId)}/decision',
      decision,
      reason,
    );
  }

  Future<void> decideAuthorityPermissionGrant({
    required String authorityId,
    required String grantId,
    required String decision,
    required String reason,
  }) async {
    _requireUuid(authorityId, 'invalid_authority_id');
    _requireUuid(grantId, 'invalid_grant_id');
    await _decideAuthorityAccess(
      '/api/v1/authorities/${Uri.encodeComponent(authorityId)}/permission-grants/${Uri.encodeComponent(grantId)}/decision',
      decision,
      reason,
    );
  }

  Future<void> _decideAuthorityAccess(
    String path,
    String decision,
    String reason,
  ) async {
    final normalizedDecision = decision.trim();
    final normalizedReason = reason.trim();
    if (normalizedDecision != 'approve' && normalizedDecision != 'reject') {
      throw const MetraApiException(400, 'invalid_authority_decision');
    }
    if (normalizedReason.length < 5 || normalizedReason.length > 2000 ||
        normalizedReason.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      throw const MetraApiException(400, 'authority_decision_reason_required');
    }
    await _send('POST', path, body: {
      'decision': normalizedDecision,
      'reason': normalizedReason,
    });
  }

  Future<ObservationArchivePage> getObservationArchive(
    String stationId, {
    String? observationType,
    DateTime? fromUtc,
    DateTime? toUtc,
    int limit = 50,
    String? cursor,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (limit < 1 || limit > 100 ||
        (cursor != null && (cursor.isEmpty || cursor.length > 256))) {
      throw const MetraApiException(400, 'invalid_archive_pagination');
    }
    if (observationType != null &&
        !const {'hourly', 'daily', 'phenomenon'}.contains(observationType)) {
      throw const MetraApiException(400, 'invalid_observation_type');
    }
    if ((fromUtc != null && !fromUtc.isUtc) ||
        (toUtc != null && !toUtc.isUtc)) {
      throw const MetraApiException(400, 'archive_bounds_must_be_utc');
    }
    if (fromUtc != null && toUtc != null && !fromUtc.isBefore(toUtc)) {
      throw const MetraApiException(400, 'invalid_archive_date_range');
    }

    final query = <String, String>{
      'limit': '$limit',
      if (cursor != null) 'cursor': cursor,
      if (observationType != null) 'observationType': observationType,
      if (fromUtc != null) 'fromUtc': fromUtc.toIso8601String(),
      if (toUtc != null) 'toUtc': toUtc.toIso8601String(),
    };
    final path = Uri(
      path: '/api/v1/stations/${Uri.encodeComponent(stationId)}/observation-archive',
      queryParameters: query,
    ).toString();
    final response = await _send('GET', path);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('invalid_observation_archive_response');
    }
    return ObservationArchivePage.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  Future<ObservationArchiveItem> getObservationArchiveDetail(
    String stationId,
    String observationId,
  ) async {
    _requireUuid(stationId, 'invalid_station_id');
    _requireUuid(observationId, 'invalid_observation_id');
    final response = await _send(
      'GET',
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/observation-archive/${Uri.encodeComponent(observationId)}',
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('invalid_observation_archive_detail');
    }
    return ObservationArchiveItem.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  Future<void> submitObservation({
    required String stationId,
    required String idempotencyKey,
    required String observationType,
    required DateTime observedAt,
    required Map<String, dynamic> payload,
    bool submit = false,
    String? accessToken,
  }) async {
    _requireUuid(stationId, 'invalid_station_id');
    if (idempotencyKey.trim().isEmpty || idempotencyKey.length > 128 ||
        idempotencyKey != idempotencyKey.trim() ||
        idempotencyKey.runes.any((rune) =>
            rune <= 0x1f || (rune >= 0x7f && rune <= 0x9f))) {
      throw const MetraApiException(400, 'invalid_idempotency_key');
    }
    if (!const {'hourly', 'daily', 'phenomenon'}.contains(observationType)) {
      throw const MetraApiException(400, 'unsupported_observation_type');
    }
    // Snapshot and bound the object before crossing the asynchronous token/network boundary.
    final encodedPayload = jsonEncode(payload);
    // The API enforces a UTF-8 byte limit; Dart String.length counts UTF-16
    // code units and would undercount Arabic and other multibyte text.
    if (utf8.encode(encodedPayload).length > 65536) {
      throw const MetraApiException(413, 'observation_payload_too_large');
    }
    final frozenPayload = jsonDecode(encodedPayload) as Map<String, dynamic>;
    await _send('POST', '/api/v1/stations/${Uri.encodeComponent(stationId)}/observations',
      accessToken: accessToken,
      body: {'idempotencyKey': idempotencyKey, 'observationType': observationType,
        'observedAt': observedAt.toUtc().toIso8601String(),
        'payload': frozenPayload, 'submit': submit});
  }

  /// Uses the existing .NET validation endpoints; it does not create or persist observations.
  Future<MetraObservationValidation> validateObservation({
    required String observationType,
    required Map<String, Object?> values,
    String? accessToken,
  }) async {
    if (observationType == 'phenomenon') {
      final body = <String, String?>{
        'phenomenonType': _asValidationString(values['phenomenonType'] ?? values['phenomenon_type']),
        'phenomenonDate': _asValidationString(values['phenomenonDate'] ?? values['phenomenon_date']),
        'startTime': _asValidationString(values['startTime'] ?? values['start_time']),
        'endTime': _asValidationString(values['endTime'] ?? values['end_time']),
        'generalNotes': _asValidationString(values['generalNotes'] ?? values['general_notes']),
      };
      final response = await _send(
        'POST',
        '/api/v1/observations/phenomena/validate',
        accessToken: accessToken,
        body: body,
      );
      return _parseValidationResponse(response);
    }
    final route = switch (observationType) {
      'hourly' => '/api/v1/observations/hourly/validate',
      'daily' => '/api/v1/observations/daily/validate',
      _ => throw const MetraApiException(400, 'unsupported_observation_validation'),
    };
    final normalized = <String, String?>{
      for (final entry in values.entries)
        entry.key: _asValidationString(entry.value),
    };
    final response = await _send(
      'POST',
      route,
      accessToken: accessToken,
      body: {'values': normalized},
    );
    return _parseValidationResponse(response);
  }

  String? _asValidationString(Object? value) {
    if (value == null) return null;
    if (value is bool) return value ? 'true' : 'false';
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  MetraObservationValidation _parseValidationResponse(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('invalid_observation_validation_response');
    }
    final map = Map<String, dynamic>.from(decoded);
    final isValid = map['isValid'];
    final rawIssues = map['issues'];
    if (isValid is! bool || rawIssues is! List) {
      throw const FormatException('invalid_observation_validation_response');
    }
    final issues = <MetraValidationIssue>[];
    for (final item in rawIssues) {
      if (item is! Map || item.keys.any((key) => key is! String)) {
        throw const FormatException('invalid_observation_validation_issue');
      }
      final row = Map<String, dynamic>.from(item);
      final field = row['field'];
      final message = row['message'];
      if (field is! String || field.trim().isEmpty ||
          message is! String || message.trim().isEmpty) {
        throw const FormatException('invalid_observation_validation_issue');
      }
      issues.add(MetraValidationIssue(field: field, message: message));
    }
    if (isValid != issues.isEmpty) {
      throw const FormatException('inconsistent_observation_validation_response');
    }
    return MetraObservationValidation(isValid: isValid, issues: issues);
  }

  /// Resolves a single authenticated session token with a bounded wait.
  /// Callers that pin a session across multiple requests should use this once
  /// and pass the returned token to each request.
  Future<String> requireAccessToken() async {
    final token = await accessTokenProvider().timeout(
      _requestTimeout,
      onTimeout: () => throw const MetraApiException(408, 'timeout'),
    );
    final normalized = token?.trim();
    if (normalized == null || normalized.isEmpty) {
      throw const MetraApiException(401, 'authentication_required');
    }
    return normalized;

  }

  Future<List<Map<String, dynamic>>> _getJsonRecords(
    String path,
    String errorCode,
  ) async {
    final response = await _send('GET', path);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) throw FormatException(errorCode);
    return decoded.map((item) {
      if (item is! Map || item.keys.any((key) => key is! String)) {
        throw FormatException(errorCode);
      }
      return Map<String, dynamic>.from(item);
    }).toList(growable: false);
  }

  Map<String, dynamic> _decodeJsonObject(http.Response response, String errorCode) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final value = decoded is List
        ? (decoded.length == 1 ? decoded.first : null)
        : decoded;
    if (value is! Map || value.keys.any((key) => key is! String)) {
      throw FormatException(errorCode);
    }
    return Map<String, dynamic>.from(value);
  }

  Future<http.Response> _send(String method, String path, {
    Map<String, dynamic>? body,
    String? accessToken,
  }) async {
    if (!isConfigured) throw const MetraApiException(503, 'api_not_configured');
    if (_requestTimeout <= Duration.zero) {
      throw const MetraApiException(400, 'invalid_request_timeout');
    }
    final token = accessToken == null
        ? await requireAccessToken()
        : accessToken.trim();
    if (token.isEmpty) {
      throw const MetraApiException(401, 'authentication_required');
    }
    final uri = _baseUri!.resolve(path);
    final request = http.Request(method, uri)
      // Never forward a bearer token through an HTTP redirect. Redirects are
      // treated as non-success responses by the status check below.
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'Authorization': 'Bearer ${token.trim()}',
      });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    late http.Response response;
    try {
      // Bound both phases separately: Client.send may itself be delayed before
      // it yields the response stream, while reading that stream may also stall.
      final streamedResponse = await _client.send(request).timeout(
        _requestTimeout,
        onTimeout: () => throw const MetraApiException(408, 'timeout'),
      );
      response = await http.Response.fromStream(streamedResponse).timeout(
        _requestTimeout,
        onTimeout: () => throw const MetraApiException(408, 'timeout'),
      );
    } on MetraApiException {
      rethrow;
    } on TimeoutException {
      throw const MetraApiException(408, 'timeout');
    } on http.ClientException {
      throw const MetraApiException(503, 'network_unavailable');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MetraApiException(response.statusCode, 'request_failed');
    }
    return response;
  }

  void close() => _client.close();
}
