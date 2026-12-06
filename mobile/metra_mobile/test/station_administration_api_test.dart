import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

void main() {
  test('station directory uses the documented authenticated API contract', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode([
          {
            'id': '7d8e6a90-0b12-4e34-8f56-123456789abc',
            'local_station_code': 'DAM-001',
            'wmo_station_id': null,
            'name_ar': 'دمشق',
            'name_en': 'Damascus',
            'station_type': 'classic',
            'operational_status': 'active',
            'approval_status': 'approved',
            'is_demo': false,
            'elevation_m': 700,
            'station_coordinates': [],
          }
        ]), 200);
      }),
    );

    final stations = await client.getStationDirectory(limit: 100, offset: 0);

    expect(captured.method, 'GET');
    expect(captured.url.path, '/api/v1/stations');
    expect(captured.url.queryParameters, {'limit': '100', 'offset': '0'});
    expect(captured.headers['authorization'], 'Bearer station-token');
    expect(stations.single.localCode, 'DAM-001');
    expect(stations.single.nameArabic, 'دمشق');
    expect(stations.single.stationType, 'classic');
    client.close();
  });

  test('station type filtering is encoded through the supported directory query', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    final stations = await client.getStationDirectory(stationType: 'automatic');

    expect(stations, isEmpty);
    expect(captured.url.path, '/api/v1/stations');
    expect(captured.url.queryParameters['stationType'], 'automatic');
    expect(captured.headers['authorization'], 'Bearer station-token');
    client.close();
  });

  test('unsupported station type is rejected before any HTTP request', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'station-token',
      client: MockClient((request) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );

    await expectLater(
      client.getStationDirectory(stationType: 'untrusted-filter'),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });
}
