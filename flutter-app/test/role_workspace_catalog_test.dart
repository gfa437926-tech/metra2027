import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/features/roles/role_workspace_catalog.dart';

void main() {
  test('role catalogue matches the canonical PostgreSQL server role allow-list', () {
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

  test('observer and station-head permissions are explicit and least-privilege', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    expect(byCode['observer']!.serverPermissions, {
      'observation.create',
      'observation.edit_own_draft',
      'observation.submit',
    });
    expect(byCode['station_head']!.serverPermissions, containsAll([
      'observation.review',
      'observation.return_for_correction',
      'registrations.station.approve',
      'users.station.view',
      'users.station.manage',
    ]));
    expect(byCode['station_head']!.serverPermissions, isNot(contains('observation.approve')));
  });

  test('auditor, chief auditor and network director have distinct scopes', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    expect(byCode['station_auditor']!.serverPermissions, {
      'observation.review',
      'observation.return_for_correction',
    });
    expect(byCode['chief_auditor']!.serverPermissions, {
      'observation.approve',
      'observation.return_for_correction',
    });
    expect(byCode['network_director']!.serverPermissions, {
      'stations.catalogue.review',
    });
  });

  test('statistics and AFTN roles remain deny-by-default until policy grants exist', () {
    final byCode = {for (final role in kRoleWorkspaces) role.code: role};
    expect(byCode['statistics_director']!.serverPermissions, isEmpty);
    expect(byCode['aftn_operator']!.serverPermissions, isEmpty);
    expect(byCode['statistics_director']!.availableNow, isEmpty);
    expect(byCode['aftn_operator']!.availableNow, isEmpty);
  });

  test('system administrator has no global bypass permission', () {
    final permissions = kRoleWorkspaces
        .singleWhere((role) => role.code == 'system_admin')
        .serverPermissions;
    expect(permissions, {
      'registrations.system.approve',
      'users.station.view',
      'users.station.manage',
    });
    expect(permissions, isNot(contains('*')));
    expect(permissions, isNot(contains('system.global_bypass')));
  });
}
