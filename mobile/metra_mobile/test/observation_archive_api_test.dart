import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';
  const observationId = '66666666-6666-4666-8666-666666666666';

  Map<String, dynamic> itemJson() => {
        'id': observationId,
        'stationId': stationId,
        'observationType': 'hourly',
        'observedAtUtc': '2026-11-10T18:00:00Z',
        'createdAtUtc': '2026-11-11T01:00:00Z',
        'sourceSystem': 'metra_local_postgresql',
        'sourceTable': 'public.metra_observations',
        'sourceRecordId': observationId,
        'payload': {'temperature': 24},
      };

  test('archive list sends station filters and parses a PostgreSQL page', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'archive-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'items': [itemJson()],
          'hasMore': false,
          'nextCursor': null,
        }), 200);
      }),
    );

    final page = await client.getObservationArchive(
      stationId,
      observationType: 'hourly',
      fromUtc: DateTime.utc(2026, 11, 1),
      toUtc: DateTime.utc(2026, 12, 1),
      limit: 25,
    );

    expect(captured.url.path,
        '/api/v1/stations/$stationId/observation-archive');
    expect(captured.url.queryParameters['observationType'], 'hourly');
    expect(captured.url.queryParameters['limit'], '25');
    expect(captured.headers['authorization'], 'Bearer archive-token');
    expect(page.items, hasLength(1));
    expect(page.items.single.payload['temperature'], 24);
    expect(page.items.single.sourceSystem, 'metra_local_postgresql');
    expect(page.items.single.createdAtUtc, DateTime.utc(2026, 11, 11, 1));
    client.close();
  });

  test('archive list rejects unsupported record types before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'archive-token',
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.getObservationArchive(stationId, observationType: 'climate'),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code,
        'code',
        'invalid_observation_type',
      )),
    );
    expect(requests, 0);
    client.close();
  });

  test('archive detail fetches an individual station record', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'archive-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode(itemJson()), 200);
      }),
    );

    final item = await client.getObservationArchiveDetail(stationId, observationId);
    expect(captured.url.path,
        '/api/v1/stations/$stationId/observation-archive/$observationId');
    expect(item.id, observationId);
    expect(item.observationType, 'hourly');
    client.close();
  });

  test('archive parser rejects invalid page and payload shapes', () {
    expect(
      () => ObservationArchivePage.fromJson({
        'items': 'not-a-list',
        'hasMore': false,
        'nextCursor': null,
      }),
      throwsFormatException,
    );

    expect(
      () => ObservationArchiveItem.fromJson({
        ...itemJson(),
        'payload': ['not-an-object'],
      }),
      throwsFormatException,
    );
  });
}
