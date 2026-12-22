import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';
import 'package:metra_mobile/api_config.dart';

void main() {
  const stationId = '11111111-1111-4111-8111-111111111111';
  test('session token resolution is bounded', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      requestTimeout: const Duration(milliseconds: 5),
      accessTokenProvider: () => Future<String?>.delayed(
        const Duration(milliseconds: 100),
        () => 'late-token',
      ),
      client: MockClient((_) async => http.Response('{}', 200)),
    );

    await expectLater(
      client.requireAccessToken(),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code,
        'code',
        'timeout',
      )),
    );
    client.close();
  });

  test('review queue authenticates and parses API rows', () async {
    late http.Request captured;
    final client = MetraApiClient(baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-access-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode([{
          'id': '22222222-2222-4222-8222-222222222222',
          'station_id': stationId, 'observation_type': 'daily',
          'observed_at': '2026-11-03T12:00:00Z', 'status': 'submitted',
          'payload': {'temperature': 28}
        }]), 200);
      }));
    final rows = await client.getReviewQueue(stationId);
    expect(captured.headers['authorization'], 'Bearer test-access-token');
    expect(rows, hasLength(1));
    expect(rows.single.payload['temperature'], 28);
    client.close();
  });

  test('station directory parses coordinate and approval state', () async {
    late http.Request captured;
    final client = MetraApiClient(baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'directory-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response.bytes(utf8.encode(jsonEncode([{
          'id': stationId, 'local_station_code': 'ST-001',
          'name_ar': 'محطة اختبار', 'name_en': 'Test station',
          'station_type': 'classic', 'operational_status': 'unverified',
          'approval_status': 'pending', 'is_demo': false,
          'station_coordinates': [{'latitude': 24.7, 'longitude': 46.7}]
        }])), 200);
      }));
    final rows = await client.getStationDirectory(stationType: 'classic');
    expect(captured.url.path, '/api/v1/stations');
    expect(captured.url.queryParameters['stationType'], 'classic');
    expect(captured.headers['authorization'], 'Bearer directory-token');
    expect(rows.single.nameArabic, 'محطة اختبار');
    expect(rows.single.hasCoordinates, isTrue);
    expect(rows.single.approvalStatus, 'pending');
    client.close();
  });



  test('station directory rejects missing or malformed demo flags', () {
    final base = <String, dynamic>{
      'id': stationId,
      'local_station_code': 'ST-001',
      'name_ar': 'محطة اختبار',
      'name_en': 'Test station',
      'station_type': 'classic',
      'operational_status': 'unverified',
      'approval_status': 'pending',
      'station_coordinates': <Map<String, dynamic>>[],
    };

    expect(
      () => StationDirectoryItem.fromJson({...base, 'is_demo': null}),
      throwsFormatException,
    );
    expect(
      () => StationDirectoryItem.fromJson({...base, 'is_demo': 'false'}),
      throwsFormatException,
    );
    expect(
      StationDirectoryItem.fromJson({...base, 'is_demo': false}).isDemo,
      isFalse,
    );
    expect(
      StationDirectoryItem.fromJson({...base, 'is_demo': true}).isDemo,
      isTrue,
    );
  });



  test('station directory accepts nullable local code and English name metadata', () {
    final row = StationDirectoryItem.fromJson({
      'id': stationId,
      'local_station_code': null,
      'name_ar': 'محطة اختبار',
      'name_en': null,
      'station_type': 'classic',
      'operational_status': 'unverified',
      'approval_status': 'pending',
      'is_demo': false,
      'station_coordinates': <Map<String, dynamic>>[],
    });

    expect(row.localCode, isEmpty);
    expect(row.nameEnglish, 'محطة اختبار');
  });

  test('station directory rejects invalid station identifiers', () {
    final base = <String, dynamic>{
      'local_station_code': 'ST-001',
      'name_ar': 'محطة اختبار',
      'name_en': 'Test station',
      'station_type': 'classic',
      'operational_status': 'unverified',
      'approval_status': 'pending',
      'is_demo': false,
      'station_coordinates': <Map<String, dynamic>>[],
    };
    expect(
      () => StationDirectoryItem.fromJson({...base, 'id': 'not-a-guid'}),
      throwsFormatException,
    );
  });

  test('station coordinates distinguish missing, valid and out-of-range values', () {
    StationDirectoryItem station(double? latitude, double? longitude) => StationDirectoryItem(
      id: stationId, localCode: 'ST-001', nameArabic: 'اختبار', nameEnglish: 'Test',
      stationType: 'classic', operationalStatus: 'unverified', approvalStatus: 'pending',
      isDemo: false, latitude: latitude, longitude: longitude);
    expect(station(24.7, 46.7).hasValidCoordinates, isTrue);
    expect(station(null, 46.7).hasValidCoordinates, isFalse);
    expect(station(91, 46.7).hasValidCoordinates, isFalse);
    expect(station(24.7, -181).hasValidCoordinates, isFalse);
  });

  test('station directory fetches every page instead of silently hiding stations', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'directory-token',
      client: MockClient((request) async {
        requests++;
        final offset = int.parse(request.url.queryParameters['offset']!);
        final count = offset == 0 ? 500 : 1;
        final rows = List.generate(count, (index) {
          final n = offset + index;
          return {
            'id': "00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}",
            'local_station_code': 'ST-$n',
            'name_ar': 'Station $n',
            'name_en': 'Station $n',
            'station_type': 'classic',
            'operational_status': 'unverified',
            'approval_status': 'pending',
            'is_demo': false,
            'station_coordinates': <Map<String, dynamic>>[],
          };
        });
        return http.Response(jsonEncode(rows), 200);
      }),
    );
    final rows = await client.getAllStationDirectory(stationType: 'classic');
    expect(requests, 2);
    expect(rows, hasLength(501));
    expect(rows.last.localCode, 'ST-500');
    client.close();
  });


  test('station directory accepts exactly the configured maximum row count', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'directory-token',
      client: MockClient((request) async {
        requests++;
        final offset = int.parse(request.url.queryParameters['offset']!);
        final limit = int.parse(request.url.queryParameters['limit']!);
        final count = offset < 10000 ? 500 : 0;
        final rows = List.generate(count.clamp(0, limit).toInt(), (index) {
          final n = offset + index;
          return {
            'id': "00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}",
            'local_station_code': 'ST-$n',
            'name_ar': 'Station $n',
            'name_en': 'Station $n',
            'station_type': 'classic',
            'operational_status': 'unverified',
            'approval_status': 'pending',
            'is_demo': false,
            'station_coordinates': <Map<String, dynamic>>[],
          };
        });
        return http.Response(jsonEncode(rows), 200);
      }),
    );

    final rows = await client.getAllStationDirectory();
    expect(rows, hasLength(10000));
    expect(requests, 21);
    client.close();
  });

  test('station directory rejects a result larger than the configured maximum', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'directory-token',
      client: MockClient((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        final limit = int.parse(request.url.queryParameters['limit']!);
        final count = offset < 10000 ? 500 : 1;
        final rows = List.generate(count.clamp(0, limit).toInt(), (index) {
          final n = offset + index;
          return {
            'id': "00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}",
            'local_station_code': 'ST-$n',
            'name_ar': 'Station $n',
            'name_en': 'Station $n',
            'station_type': 'classic',
            'operational_status': 'unverified',
            'approval_status': 'pending',
            'is_demo': false,
            'station_coordinates': <Map<String, dynamic>>[],
          };
        });
        return http.Response(jsonEncode(rows), 200);
      }),
    );

    await expectLater(
      client.getAllStationDirectory(),
      throwsA(isA<MetraApiException>().having(
        (error) => error.statusCode,
        'statusCode',
        413,
      )),
    );
    client.close();
  });


  test('station directory rejects duplicate identifiers across pages', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'directory-token',
      client: MockClient((request) async {
        final offset = int.parse(request.url.queryParameters['offset']!);
        final count = offset == 0 ? 500 : 1;
        final rows = List.generate(count, (index) {
          final n = offset == 0 ? index : 0;
          return {
            'id': "00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}",
            'local_station_code': 'ST-$offset-$index',
            'name_ar': 'Station $offset $index',
            'name_en': 'Station $offset $index',
            'station_type': 'classic',
            'operational_status': 'unverified',
            'approval_status': 'pending',
            'is_demo': false,
            'station_coordinates': <Map<String, dynamic>>[],
          };
        });
        return http.Response(jsonEncode(rows), 200);
      }),
    );

    await expectLater(
      client.getAllStationDirectory(),
      throwsFormatException,
    );
    client.close();
  });

  test('requires access token', () async {
    final client = MetraApiClient(baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => null,
      client: MockClient((_) async => http.Response('[]', 200)));
    await expectLater(client.getReviewQueue(stationId),
      throwsA(isA<MetraApiException>().having((e) => e.statusCode, 'statusCode', 401)));
    client.close();
  });

  test('requires HTTPS API origin', () async {
    final client = MetraApiClient(baseUrl: 'http://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async => http.Response('[]', 200)));
    await expectLater(client.getReviewQueue(stationId),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'api_not_configured')));
    client.close();
  });

  test('bounds queue limit', () async {
    final client = MetraApiClient(baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async => http.Response('[]', 200)));
    await expectLater(client.getReviewQueue(stationId, limit: 101),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'invalid_limit')));
    client.close();
  });
  test('API is not configured when the build-time URL is missing', () {
    final client = MetraApiClient(
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    expect(client.isConfigured, isFalse);
    expect(ApiConfig.isConfigured, isFalse);
    client.close();
  });

  test('rejects API URLs containing credentials, query or fragment', () {
    expect(ApiConfig.isValidUrl('https://user:secret@api.example.test'), isFalse);
    expect(ApiConfig.isValidUrl('https://api.example.test?token=secret'), isFalse);
    expect(ApiConfig.isValidUrl('https://api.example.test#section'), isFalse);
    expect(ApiConfig.isValidUrl('https://api.example.test/api/v1'), isFalse);
    expect(ApiConfig.isValidUrl('https://api.example.test/'), isTrue);
    expect(ApiConfig.isValidUrl('https://api.example.test'), isTrue);
  });


  test('submission snapshots payload and keeps station and idempotency context', () async {
    late http.Request captured;
    final mutablePayload = <String, dynamic>{'temperature': 27};
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'submit-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('{}', 200);
      }),
    );

    final pending = client.submitObservation(
      stationId: stationId,
      idempotencyKey: 'operation-unique-key-01',
      observationType: 'daily',
      observedAt: DateTime.utc(2026, 12, 6, 3),
      payload: mutablePayload,
      submit: true,
    );
    mutablePayload['temperature'] = 99;
    await pending;

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(captured.url.path, '/api/v1/stations/$stationId/observations');
    expect(body['idempotencyKey'], 'operation-unique-key-01');
    expect(body['submit'], isTrue);
    expect((body['payload'] as Map)['temperature'], 27);
    client.close();
  });

  test('rejects malformed station IDs before making a request', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );

    await expectLater(
      client.getReviewQueue('not-a-uuid'),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'invalid_station_id')),
    );
    expect(requests, 0);
    client.close();
  });

  test('submit input bounds match the server request guard', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    Future<void> submit({
      String key = 'bounded-operation-key',
      String type = 'daily',
      Map<String, dynamic> payload = const {'temperature': 20},
    }) => client.submitObservation(
      stationId: stationId,
      idempotencyKey: key,
      observationType: type,
      observedAt: DateTime.utc(2026, 12, 6),
      payload: payload,
      submit: true,
    );

    await expectLater(
      submit(key: 'k' * 129),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'invalid_idempotency_key')),
    );
    await expectLater(
      submit(key: 'invalid\u0085key'),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'invalid_idempotency_key')),
    );
    await expectLater(
      submit(type: 'unapproved'),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'unsupported_observation_type')),
    );
    await expectLater(
      submit(payload: {'notes': 'x' * 65537}),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'observation_payload_too_large')),
    );
    await expectLater(
      submit(payload: {'notes': 'ا' * 33000}),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code, 'code', 'observation_payload_too_large')),
    );
    expect(requests, 0);
    client.close();
  });

  test('hourly validation uses the existing route and pinned session token', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'fallback-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({'isValid': true, 'issues': []}), 200);
      }),
    );

    final result = await client.validateObservation(
      observationType: 'hourly',
      values: const {'dryTemp': 24, 'stationPressure': 1004},
      accessToken: 'pinned-session-token',
    );

    expect(result.isValid, isTrue);
    expect(captured.url.path, '/api/v1/observations/hourly/validate');
    expect(captured.headers['authorization'], 'Bearer pinned-session-token');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['values'], {'dryTemp': '24', 'stationPressure': '1004'});
    client.close();
  });

  test('API request timeout is reported as an uncertain outcome', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      requestTimeout: const Duration(milliseconds: 20),
      client: MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.submitObservation(
        stationId: stationId,
        idempotencyKey: 'timeout-operation-key',
        observationType: 'daily',
        observedAt: DateTime.utc(2026, 12, 6),
        payload: const {'temperature': 22},
        submit: true,
      ),
      throwsA(isA<MetraApiException>()
          .having((error) => error.code, 'code', 'timeout')),
    );
    client.close();
  });

  test('network transport errors are mapped without exposing internals', () async {
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async {
        throw http.ClientException('socket details must not reach UI');
      }),
    );

    await expectLater(
      client.getReviewQueue(stationId),
      throwsA(isA<MetraApiException>()
          .having((error) => error.code, 'code', 'network_unavailable')),
    );
    client.close();
  });


  test('registration routes use the existing server contracts', () async {
    final requests = <http.Request>[];
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'registration-token',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/registration-roles') {
          return http.Response('[]', 200);
        }
        if (request.url.path == '/api/v1/account/registration-status') {
          return http.Response(jsonEncode({'status': 'approved'}), 200);
        }
        return http.Response(jsonEncode({'id': 'request-1', 'status': 'pending'}), 201);
      }),
    );

    expect(await client.getRegistrationRoles(), isEmpty);
    expect((await client.getMyRegistrationStatus())['status'], 'approved');
    final submitted = await client.submitRegistrationRequest(
      firstName: 'أحمد',
      fatherName: 'محمد',
      lastName: 'علي',
      roleCode: 'observer',
      stationId: stationId,
      idempotencyKey: 'registration-idempotency-1',
    );
    expect(submitted['status'], 'pending');
    final request = requests.last;
    expect(request.method, 'POST');
    expect(request.url.path, '/api/v1/registration-requests');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['termsVersion'], 'metra-terms-2026-11');
    expect(body['idempotencyKey'], 'registration-idempotency-1');
    expect(body['stationId'], stationId);
    client.close();
  });

  test('station assignment sends required reason and validity window', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'assignment-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('', 204);
      }),
    );

    await client.requestStationAssignment(
      stationId: stationId,
      userId: '22222222-2222-4222-8222-222222222222',
      roleCode: 'observer',
      reason: 'تغطية مناوبة الرصد',
    );
    expect(captured.url.path, '/api/v1/stations/$stationId/assignments');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['reason'], 'تغطية مناوبة الرصد');
    expect(DateTime.tryParse(body['validFrom'] as String), isNotNull);
    client.close();
  });

  test('station assignment rejects a missing reason before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'assignment-token',
      client: MockClient((_) async {
        requests++;
        return http.Response('', 204);
      }),
    );

    await expectLater(
      client.requestStationAssignment(
        stationId: stationId,
        userId: '22222222-2222-4222-8222-222222222222',
        roleCode: 'observer',
        reason: '  ',
      ),
      throwsA(isA<MetraApiException>().having(
        (error) => error.code,
        'code',
        'invalid_assignment_reason',
      )),
    );
    expect(requests, 0);
    client.close();
  });

  test('station and authority queue bounds fail before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'admin-token',
      client: MockClient((_) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );

    expect(
      () => client.getStationRegistrationRequests('not-a-uuid'),
      throwsA(isA<MetraApiException>()),
    );
    expect(
      () => client.getAuthorityAccessQueue(
        '22222222-2222-4222-8222-222222222222',
        kind: 'untrusted-kind',
      ),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });
  test('authenticated requests never follow redirects', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'redirect-sensitive-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response('', 302, headers: {
          'location': 'https://attacker.example/collect',
        });
      }),
    );

    await expectLater(
      client.getRegistrationRoles(),
      throwsA(isA<MetraApiException>().having(
        (error) => error.statusCode,
        'statusCode',
        302,
      )),
    );
    expect(captured.followRedirects, isFalse);
    expect(captured.headers['Authorization'], 'Bearer redirect-sensitive-token');
    client.close();
  });

  test('returned observations use an owner-scoped station route and parse review notes', () async {
    late http.Request captured;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'returned-observations-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response.bytes(
          utf8.encode(jsonEncode([
            {
              'id': '22222222-2222-4222-8222-222222222222',
              'station_id': stationId,
              'observation_type': 'daily',
              'observed_at': '2026-11-03T12:00:00Z',
              'updated_at': '2026-11-03T14:00:00Z',
              'status': 'returned',
              'review_note': 'أكمل قيمة درجة الحرارة العظمى',
              'payload': {'tmax': 31.2}
            }
          ])),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );

    final returned = await client.getReturnedObservations(stationId, limit: 25);
    expect(captured.method, 'GET');
    expect(captured.url.path, '/api/v1/stations/$stationId/observations/returned');
    expect(captured.url.queryParameters['limit'], '25');
    expect(captured.headers['authorization'], 'Bearer returned-observations-token');
    expect(returned, hasLength(1));
    expect(returned.single.status, 'returned');
    expect(returned.single.reviewNote, 'أكمل قيمة درجة الحرارة العظمى');
    expect(returned.single.payload['tmax'], 31.2);
    client.close();
  });

  test('resubmission preserves the same observation ID and sends a frozen corrected payload', () async {
    late http.Request captured;
    final payload = <String, dynamic>{'tmax': 31.2, 'notes': 'corrected'};
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'resubmit-token',
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({
          'id': '22222222-2222-4222-8222-222222222222',
          'status': 'submitted',
          'replayed': false,
        }), 200);
      }),
    );

    final pending = client.resubmitReturnedObservation(
      stationId: stationId,
      observationId: '22222222-2222-4222-8222-222222222222',
      observationType: 'daily',
      observedAt: DateTime.utc(2026, 11, 3, 12),
      payload: payload,
    );
    payload['tmax'] = 99;
    final result = await pending;

    expect(captured.method, 'POST');
    expect(
      captured.url.path,
      '/api/v1/stations/$stationId/observations/22222222-2222-4222-8222-222222222222/resubmit',
    );
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['observationType'], 'daily');
    expect(body['observedAt'], '2026-11-03T12:00:00.000Z');
    expect((body['payload'] as Map)['tmax'], 31.2);
    expect(result['status'], 'submitted');
    expect(result['replayed'], isFalse);
    client.close();
  });

  test('returned queue and resubmission reject malformed scope before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'token',
      client: MockClient((_) async {
        requests++;
        return http.Response('[]', 200);
      }),
    );

    await expectLater(
      client.getReturnedObservations('not-a-uuid'),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'invalid_station_id')),
    );
    await expectLater(
      client.resubmitReturnedObservation(
        stationId: stationId,
        observationId: 'not-a-uuid',
        observationType: 'daily',
        observedAt: DateTime.utc(2026, 11, 3),
        payload: const {'tmax': 31},
      ),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'invalid_observation_id')),
    );
    await expectLater(
      client.resubmitReturnedObservation(
        stationId: stationId,
        observationId: '22222222-2222-4222-8222-222222222222',
        observationType: 'forecast',
        observedAt: DateTime.utc(2026, 11, 3),
        payload: const {'tmax': 31},
      ),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'unsupported_observation_type')),
    );
    await expectLater(
      client.getReturnedObservations(stationId, limit: 101),
      throwsA(isA<MetraApiException>().having((e) => e.code, 'code', 'invalid_limit')),
    );
    expect(requests, 0);
    client.close();
  });

}
