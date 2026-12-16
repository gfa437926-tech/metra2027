import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

void main() {
  const authorityId = '11111111-1111-4111-8111-111111111111';

  test('authority capabilities are fetched and parsed as server decisions', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/authorities/$authorityId/capabilities');
      expect(request.headers['authorization'], 'Bearer test-token');
      return http.Response(
        jsonEncode({
          'authorityId': authorityId,
          'capabilities': {
            'authority.access.review': true,
            'authority.access.revoke': false,
          },
          'source': 'server_authorization',
        }),
        200,
      );
    });
    final api = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'test-token',
      client: client,
    );

    final result = await api.getAuthorityCapabilities(authorityId);

    expect(result.authorityId, authorityId);
    expect(result.allows('authority.access.review'), isTrue);
    expect(result.allows('authority.access.revoke'), isFalse);
    expect(result.allows('authority.unknown'), isFalse);
    api.close();
  });

  test('authority capability parser rejects malformed permission values', () {
    expect(
      () => AuthorityCapabilities.fromJson({
        'authorityId': authorityId,
        'capabilities': {'authority.access.review': 'true'},
      }),
      throwsFormatException,
    );
  });
}
