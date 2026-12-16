import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/roles/role_workspace_catalog.dart';

void main() {
  test('role catalogue contains exactly the PostgreSQL seed role codes', () {
    final codes = kRoleWorkspaces.map((role) => role.code).toSet();
    expect(codes, {
      'observer',
      'station_head',
      'station_auditor',
      'chief_auditor',
      'network_director',
      'statistics_director',
      'aftn_operator',
      'system_admin',
    });
  });

  test('station head exposes only permissions actually seeded in PostgreSQL', () {
    final role = kRoleWorkspaces.singleWhere((item) => item.code == 'station_head');
    expect(role.serverPermissions, {
      'registrations.station.approve',
      'users.station.view',
      'users.station.manage',
    });
    expect(role.serverPermissions, isNot(contains('observation.review')));
    expect(role.serverPermissions, isNot(contains('observation.approve')));
  });

  test('network director and system admin match exact seed allow-list', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    expect(byCode['network_director']!.serverPermissions, {
      'stations.catalogue.review',
    });
    expect(byCode['system_admin']!.serverPermissions, {
      'registrations.system.approve',
      'users.station.view',
      'users.station.manage',
      'authority.access.review',
      'authority.access.revoke',
    });
    expect(byCode['system_admin']!.serverPermissions, isNot(contains('*')));
  });

  test('observation role permissions remain denied until an approved DB mapping exists', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    for (final code in [
      'observer',
      'station_auditor',
      'chief_auditor',
    ]) {
      expect(byCode[code]!.serverPermissions, isEmpty, reason: code);
      expect(byCode[code]!.availableNow, isEmpty, reason: code);
    }
    final allPermissions = kRoleWorkspaces
        .expand((role) => role.serverPermissions)
        .toSet();
    expect(allPermissions.where((permission) => permission.startsWith('observation.')), isEmpty);
  });

  test('statistics and AFTN roles remain deny-by-default', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    expect(byCode['statistics_director']!.serverPermissions, isEmpty);
    expect(byCode['aftn_operator']!.serverPermissions, isEmpty);
    expect(byCode['statistics_director']!.availableNow, isEmpty);
    expect(byCode['aftn_operator']!.availableNow, isEmpty);
  });
}
