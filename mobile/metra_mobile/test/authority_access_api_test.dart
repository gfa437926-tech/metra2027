import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:metra_mobile/core/api/metra_api_client.dart';

const authorityId = '11111111-1111-4111-8111-111111111111';
const accessId = '22222222-2222-4222-8222-222222222222';

void main() {
  test('authority access reads and decisions use the documented API contracts', () async {
    final requests = <http.Request>[];
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-token',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode([{'id': accessId, 'status': 'pending'}]),
          200,
        );
      }),
    );

    final authorities = await client.getAuthorities();
    final membershipRoles = await client.getAuthorityMembershipRoles(authorityId);
    final permissionOptions = await client.getAuthorityPermissionOptions(authorityId);
    final membershipQueue = await client.getAuthorityAccessQueue(
      authorityId,
      kind: 'membership',
    );
    final permissionQueue = await client.getAuthorityAccessQueue(
      authorityId,
      kind: 'permission_grant',
    );
    final audit = await client.getAuthorityAccessAudit(authorityId);

    await client.decideAuthorityMembership(
      authorityId: authorityId,
      membershipId: accessId,
      decision: 'approve',
      reason: 'تم التحقق من صفة الجهة',
    );
    await client.decideAuthorityPermissionGrant(
      authorityId: authorityId,
      grantId: accessId,
      decision: 'reject',
      reason: 'الصلاحية المطلوبة أوسع من الحاجة',
    );

    expect(authorities.single['id'], accessId);
    expect(membershipRoles.single['status'], 'pending');
    expect(permissionOptions.single['status'], 'pending');
    expect(membershipQueue.single['id'], accessId);
    expect(permissionQueue.single['id'], accessId);
    expect(audit.single['id'], accessId);
    expect(requests.map((request) => request.method).toList(), [
      'GET', 'GET', 'GET', 'GET', 'GET', 'GET', 'POST', 'POST',
    ]);
    expect(requests.map((request) => request.url.path).toList(), [
      '/api/v1/authorities',
      '/api/v1/authorities/$authorityId/membership-roles',
      '/api/v1/authorities/$authorityId/permission-options',
      '/api/v1/authorities/$authorityId/access-queue',
      '/api/v1/authorities/$authorityId/access-queue',
      '/api/v1/authorities/$authorityId/access-audit',
      '/api/v1/authorities/$authorityId/memberships/$accessId/decision',
      '/api/v1/authorities/$authorityId/permission-grants/$accessId/decision',
    ]);
    expect(requests[3].url.queryParameters['kind'], 'membership');
    expect(requests[4].url.queryParameters['kind'], 'permission_grant');
    expect(requests.every((request) =>
      request.headers['authorization'] == 'Bearer authority-token'), isTrue);
    final membershipBody = jsonDecode(requests[6].body) as Map<String, dynamic>;
    final permissionBody = jsonDecode(requests[7].body) as Map<String, dynamic>;
    expect(membershipBody['decision'], 'approve');
    expect(membershipBody['reason'], 'تم التحقق من صفة الجهة');
    expect(permissionBody['decision'], 'reject');
    expect(permissionBody['reason'], 'الصلاحية المطلوبة أوسع من الحاجة');
    client.close();
  });

  test('authority decision refuses missing reason before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-token',
      client: MockClient((request) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.decideAuthorityMembership(
        authorityId: authorityId,
        membershipId: accessId,
        decision: 'approve',
        reason: '  ',
      ),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });
  test('authority membership/grant requests and revocations use existing routes', () async {
    final requests = <http.Request>[];
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-token',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );

    await client.requestAuthorityMembership(
      authorityId: authorityId,
      roleCode: 'member_observer',
      reason: 'طلب عضوية للمشاركة العلمية',
    );
    await client.requestAuthorityPermissionGrant(
      authorityId: authorityId,
      permissionCode: 'observations.review',
      reason: 'الحاجة إلى مراجعة النشرات',
    );
    await client.revokeAuthorityMembership(
      authorityId: authorityId,
      membershipId: accessId,
      reason: 'انتهت صفة العضوية',
    );
    await client.revokeAuthorityPermissionGrant(
      authorityId: authorityId,
      grantId: accessId,
      reason: 'انتهت الحاجة للصلاحية',
    );

    expect(requests.map((request) => request.method).toList(),
        ['POST', 'POST', 'POST', 'POST']);
    expect(requests.map((request) => request.url.path).toList(), [
      '/api/v1/authorities/$authorityId/memberships',
      '/api/v1/authorities/$authorityId/permission-grants',
      '/api/v1/authorities/$authorityId/memberships/$accessId/revocation',
      '/api/v1/authorities/$authorityId/permission-grants/$accessId/revocation',
    ]);
    final membershipBody = jsonDecode(requests[0].body) as Map<String, dynamic>;
    expect(membershipBody['userId'], isNull);
    expect(membershipBody['roleCode'], 'member_observer');
    expect(membershipBody['reason'], 'طلب عضوية للمشاركة العلمية');

    final grantBody = jsonDecode(requests[1].body) as Map<String, dynamic>;
    expect(grantBody['permissionCode'], 'observations.review');
    expect(grantBody['reason'], 'الحاجة إلى مراجعة النشرات');

    expect(
      (jsonDecode(requests[2].body) as Map<String, dynamic>)['reason'],
      'انتهت صفة العضوية',
    );
    expect(
      (jsonDecode(requests[3].body) as Map<String, dynamic>)['reason'],
      'انتهت الحاجة للصلاحية',
    );
    expect(requests.every((request) =>
        request.headers['authorization'] == 'Bearer authority-token'), isTrue);
    client.close();
  });

  test('authority request and revocation reasons are validated before network access', () async {
    var requests = 0;
    final client = MetraApiClient(
      baseUrl: 'https://api.example.test',
      accessTokenProvider: () async => 'authority-token',
      client: MockClient((request) async {
        requests++;
        return http.Response('{}', 200);
      }),
    );

    await expectLater(
      client.requestAuthorityMembership(
        authorityId: authorityId,
        roleCode: 'member_observer',
        reason: '   ',
      ),
      throwsA(isA<MetraApiException>()),
    );
    await expectLater(
      client.requestAuthorityPermissionGrant(
        authorityId: authorityId,
        permissionCode: 'observations.review',
        reason: 'قصير',
      ),
      throwsA(isA<MetraApiException>()),
    );
    await expectLater(
      client.revokeAuthorityMembership(
        authorityId: authorityId,
        membershipId: accessId,
        reason: '   ',
      ),
      throwsA(isA<MetraApiException>()),
    );
    await expectLater(
      client.revokeAuthorityPermissionGrant(
        authorityId: authorityId,
        grantId: accessId,
        reason: 'غير صالح\\n',
      ),
      throwsA(isA<MetraApiException>()),
    );
    expect(requests, 0);
    client.close();
  });

}
