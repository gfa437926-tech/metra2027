import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

const stationId = '7d8e6a90-0b12-4e34-8f56-123456789abc';
const requestId = '8d8e6a90-0b12-4e34-8f56-123456789abc';

void main() {
  test('station users are fetched only through the station-scoped endpoint', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode([
          {'user_id': 'u-1', 'role_code': 'observer'}
        ]), 200);
      }),
    );

    final users = await client.getStationUsers(stationId, limit: 100);

    expect(captured.method, 'GET');
    expect(captured.url.path, '/api/v1/stations/$stationId/users');
    expect(captured.url.queryParameters['limit'], '100');
    expect(captured.headers['authorization'], 'Bearer station-token');
    expect(users.single['role_code'], 'observer');
    client.close();
  });

  test('station registration decision uses the backend route and request contract', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('{}', 200);
      }),
    );

    await client.decideStationRegistrationRequest(
      stationId: stationId,
      requestId: requestId,
      decision: 'reject',
      note: 'بيانات غير مكتملة',
    );

    expect(captured.method, 'POST');
    expect(captured.url.path,
      '/api/v1/stations/$stationId/registration-requests/$requestId/decision');
    expect(captured.headers['authorization'], 'Bearer station-token');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['decision'], 'reject');
    expect(body['note'], 'بيانات غير مكتملة');
    client.close();
  });

  test('registration rejection requires a non-empty reason before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.decideStationRegistrationRequest(
        stationId: stationId,
        requestId: requestId,
        decision: 'reject',
        note: '   ',
      ),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });
  test('station administration reads users, registration queue and audit only for selected station', () async {
    final paths = <String>[];
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'admin-token',
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/audit-log')) {
          return http.Response(jsonEncode([
            {
              'id': 1,
              'entity_type': 'station',
              'entity_id': stationId,
              'action': 'update',
              'actor_id': null,
              'reason': null,
              'occurred_at': '2026-11-11T12:00:00Z',
              'target_user_id': null,
              'role_code': null,
              'previous_status': null,
              'resulting_status': null,
              'valid_from': null,
              'valid_to': null,
            }
          ]), 200);
        }
        return http.Response(jsonEncode([
          {'id': requestId, 'status': 'pending'}
        ]), 200);
      }),
    );

    final users = await client.getStationUsers(stationId);
    final requests = await client.getStationRegistrationRequests(stationId);
    final audit = await client.getStationAuditLog(stationId);

    expect(users.single['status'], 'pending');
    expect(requests.single['id'], requestId);
    expect(audit.single.id, 1);
    expect(audit.single.action, 'update');
    expect(paths, [
      '/api/v1/stations/$stationId/users',
      '/api/v1/stations/$stationId/registration-requests',
      '/api/v1/stations/$stationId/audit-log',
    ]);
    client.close();
  });

  test('station administration remains server-authorized when a read is forbidden', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'observer-token',
      client: MockClient((request) async => http.Response('{"error":"forbidden"}', 403)),
    );

    await expectLater(
      client.getStationUsers(stationId),
      throwsA(
        isA<MetraApiException>().having((error) => error.statusCode, 'statusCode', 403),
      ),
    );
    client.close();
  });

  test('station assignment reads and decisions use the documented station routes', () async {
    final requests = <http.Request>[];
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'assignment-token',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode([
          {'role_code': 'observer'}
        ]), 200);
      }),
    );

    final roles = await client.getStationAssignableRoles(stationId);
    await client.requestStationAssignment(
      stationId: stationId,
      userId: requestId,
      roleCode: 'observer',
      reason: 'تغطية مناوبة الرصد',
      validFrom: DateTime.utc(2026, 12, 1),
    );
    await client.decideStationAssignment(
      stationId: stationId,
      assignmentId: requestId,
      decision: 'approve',
      note: 'تم التحقق من الحاجة التشغيلية',
    );
    await client.revokeStationAssignment(
      stationId: stationId,
      assignmentId: requestId,
      reason: 'انتهاء الحاجة التشغيلية',
    );

    expect(roles.single['role_code'], 'observer');
    expect(requests.map((request) => request.method).toList(), [
      'GET', 'POST', 'POST', 'POST',
    ]);
    expect(requests.map((request) => request.url.path).toList(), [
      '/api/v1/stations/$stationId/assignable-roles',
      '/api/v1/stations/$stationId/assignments',
      '/api/v1/stations/$stationId/assignments/$requestId/decision',
      '/api/v1/stations/$stationId/assignments/$requestId/revoke',
    ]);
    final createBody = jsonDecode(requests[1].body) as Map<String, dynamic>;
    expect(createBody['userId'], requestId);
    expect(createBody['roleCode'], 'observer');
    expect(createBody['reason'], 'تغطية مناوبة الرصد');
    final decisionBody = jsonDecode(requests[2].body) as Map<String, dynamic>;
    expect(decisionBody['decision'], 'approve');
    expect(requests.every((request) =>
      request.headers['authorization'] == 'Bearer assignment-token'), isTrue);
    client.close();
  });

  test('station assignment rejects unsupported roles before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'assignment-token',
      client: MockClient((request) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.requestStationAssignment(
        stationId: stationId,
        userId: requestId,
        roleCode: 'system_admin',
        reason: 'غير مسموح بهذا الدور',
      ),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });

}
