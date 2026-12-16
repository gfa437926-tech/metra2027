import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

void main() {
  test('station users are fetched only through the station-scoped endpoint', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response.bytes(utf8.encode(jsonEncode([
          {'user_id': 'u-1', 'first_name': 'أحمد', 'father_name': 'محمد', 'last_name': 'علي', 'phone': '+000000000', 'assignment_role_code': 'observer', 'assignment_status': 'approved', 'account_state': 'active', 'role_name_ar': 'راصد'}
        ])), 200);
      }),
    );
    final users = await client.getStationUsers('station-uuid');
    expect(captured.url.path, '/api/v1/stations/station-uuid/users');
    expect(captured.headers['authorization'], 'Bearer station-token');
    expect(users.single['first_name'], 'أحمد');
    expect(users.single['father_name'], 'محمد');
    expect(users.single['last_name'], 'علي');
    expect(users.single['assignment_role_code'], 'observer');
    expect(users.single['assignment_status'], 'approved');
    expect(users.single['account_state'], 'active');
    expect(users.single['role_name_ar'], 'راصد');
    client.close();
  });

  test('station user directory rejects invalid limits before sending a request', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((_) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );
    await expectLater(
      client.getStationUsers('station-uuid', limit: 501),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'invalid_station_user_query')),
    );
    expect(requests, 0);
    client.close();
  });

  test('station registration queue parses the documented nested read model', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response.bytes(utf8.encode(jsonEncode([
          {
            'id': 'request-1',
            'user_id': 'user-1',
            'requested_station_id': 'station-uuid',
            'requested_role_code': 'observer',
            'status': 'pending_station_approval',
            'phone_snapshot': '+000000000',
            'submitted_at': '2026-12-16T10:00:00Z',
            'metra_user_profiles': {
              'first_name': 'أحمد',
              'father_name': 'محمد',
              'last_name': 'علي',
            },
            'metra_role_catalogue': {
              'name_ar': 'راصد',
              'name_en': 'Observer',
            },
            'station_catalogue': {
              'name_ar': 'محطة الاختبار',
              'name_en': 'Test station',
              'local_station_code': 'ST-001',
            },
          },
        ])), 200);
      }),
    );

    final rows = await client.getStationRegistrationRequests('station-uuid');

    expect(captured.method, 'GET');
    expect(captured.url.path,
      '/api/v1/stations/station-uuid/registration-requests');
    expect(captured.url.queryParameters['limit'], '50');
    expect(captured.headers['authorization'], 'Bearer station-token');
    expect(rows.single['status'], 'pending_station_approval');
    expect((rows.single['metra_user_profiles'] as Map)['first_name'], 'أحمد');
    expect((rows.single['metra_role_catalogue'] as Map)['name_ar'], 'راصد');
    expect((rows.single['station_catalogue'] as Map)['local_station_code'], 'ST-001');
    client.close();
  });

  test('registration queue rejects invalid station or limit without request', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((_) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );
    await expectLater(
      client.getStationRegistrationRequests('', limit: 20),
      throwsA(isA<MetraApiException>()),
    );
    await expectLater(
      client.getStationRegistrationRequests('station-uuid', limit: 101),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });

  test('station registration decision uses the approved endpoint contract', () async {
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
      stationId: 'station-uuid',
      requestId: 'request-uuid',
      decision: 'reject',
      note: 'بيانات غير مكتملة',
    );
    expect(captured.method, 'POST');
    expect(captured.url.path, '/api/v1/stations/station-uuid/registration-requests/request-uuid/decision');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['decision'], 'reject');
    expect(body['note'], 'بيانات غير مكتملة');
    client.close();
  });
}
