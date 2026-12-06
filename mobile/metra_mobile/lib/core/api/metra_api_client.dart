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
    for (final key in ['id','local_station_code','name_ar','name_en','station_type','operational_status','approval_status']) {
      if (json[key] is! String) throw const FormatException('invalid_station_directory_item');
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
      localCode: json['local_station_code'] as String,
      nameArabic: json['name_ar'] as String, nameEnglish: json['name_en'] as String,
      stationType: json['station_type'] as String,
      operationalStatus: json['operational_status'] as String,
      approvalStatus: json['approval_status'] as String, isDemo: json['is_demo'] == true,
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
  bool get isConfigured => ApiConfig.isValidUrl(_baseUri?.toString() ?? '');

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
    return decoded.map((item) => StationDirectoryItem.fromJson(
      Map<String, dynamic>.from(item as Map))).toList(growable: false);
  }

  Future<List<StationDirectoryItem>> getAllStationDirectory({
    String? stationType,
  }) async {
    const pageSize = 500;
    const maximumRows = 10000;
    final stations = <StationDirectoryItem>[];
    for (var offset = 0; offset < maximumRows; offset += pageSize) {
      final page = await getStationDirectory(
        limit: pageSize,
        offset: offset,
        stationType: stationType,
      );
      stations.addAll(page);
      if (page.length < pageSize) return stations;
    }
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
        idempotencyKey != idempotencyKey.trim()) {
      throw const MetraApiException(400, 'invalid_idempotency_key');
    }
    if (!const {'hourly', 'daily', 'phenomenon'}.contains(observationType)) {
      throw const MetraApiException(400, 'unsupported_observation_type');
    }
    // Snapshot and bound the object before crossing the asynchronous token/network boundary.
    final encodedPayload = jsonEncode(payload);
    if (encodedPayload.length > 65536) {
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
    final request = http.Request(method, uri)..headers.addAll({
      'Accept': 'application/json', 'Authorization': 'Bearer ${token.trim()}'});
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
