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
}
