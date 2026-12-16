import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/roles/metra_workspace_access.dart';

void main() {
  test('station workspaces require exact server-returned station grants', () {
    final access = MetraWorkspaceAccess({
      'account_state': 'active',
      'authority_scopes': [
        {
          'authority_id': 'authority-1',
          'role_code': 'station_head',
          'permissions': ['authority.access.review'],
        },
      ],
      'station_scopes': [
        {
          'station_id': 'station-1',
          'authority_id': 'authority-1',
          'role_code': 'station_head',
          'permissions': ['users.station.view', 'users.station.manage'],
        },
      ],
    });

    expect(access.canManageStationUsers, isTrue);
    expect(access.canViewStationAudit, isTrue);
    expect(access.canReviewAuthorityAccess, isTrue);
    expect(access.canUseStation('station-1'), isTrue);
    expect(access.canUseStation('station-2'), isFalse);
    expect(access.canCreateObservations, isFalse);
    expect(access.canReviewObservations, isFalse);
  });

  test('unseeded observation roles receive no operational workspace', () {
    final access = MetraWorkspaceAccess({
      'account_state': 'active',
      'authority_scopes': [
        {'authority_id': 'authority-1', 'role_code': 'observer', 'permissions': []},
      ],
      'station_scopes': [
        {'station_id': 'station-1', 'authority_id': 'authority-1', 'role_code': 'observer', 'permissions': []},
      ],
    });

    expect(access.canCreateObservations, isFalse);
    expect(access.canReviewObservations, isFalse);
    expect(access.canViewReports, isFalse);
    expect(access.canUseForecasting, isFalse);
    expect(access.canUseMaintenance, isFalse);
    expect(access.canUseClimatol, isFalse);
    expect(access.canUseAi, isFalse);
    expect(access.canUseAftn, isFalse);
  });

  test('system administrator authority grants do not create station scopes', () {
    final access = MetraWorkspaceAccess({
      'account_state': 'active',
      'authority_scopes': [
        {
          'authority_id': 'authority-2',
          'role_code': 'system_admin',
          'permissions': ['authority.access.review', 'authority.access.revoke'],
        },
      ],
      'station_scopes': [],
    });

    expect(access.canReviewAuthorityAccess, isTrue);
    expect(access.primaryAuthorityId, 'authority-2');
    expect(access.allowedStationIds, isEmpty);
    expect(access.canManageStationUsers, isFalse);
    expect(access.canUseStation('station-1'), isFalse);
  });

  test('malformed or missing scope payloads fail closed', () {
    final access = MetraWorkspaceAccess({
      'account_state': 'active',
      'authority_scopes': 'not-a-list',
      'station_scopes': null,
    });

    expect(access.authorityScopes, isEmpty);
    expect(access.stationScopes, isEmpty);
    expect(access.allPermissions, isEmpty);
  });
}
